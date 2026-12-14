unit lab.scale.deferred;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, mormot.core.base, mormot.net.server,
  lab.scale.analytics;

type
  // Only copied values and a borrowed server. Never retain the request context.
  TDeferredTicket = record
    Server: THttpServerGeneric;
    Handle: TConnectionAsyncHandle;
    Seq, DeadlineUs: Int64;
    Target: RawUtf8;
  end;

  // A single dispatcher owns response attempts; separate from SQLite worker.
  TDeferredDispatcher = class(TThread)
  private
    FEngine: TClickEngine;
    FGate: TCriticalSection;
    FReadable: TEvent;
    FQueue: array of TDeferredTicket;
    FHead, FTail, FQueued, FPending, FPeak: Integer;
    FAccepted, FRejected, FAttempt302, FAttempt503, FErrors: Int64;
    FClosed, FStarted, FJoined: Boolean;
    function Take(out Ticket: TDeferredTicket): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Engine: TClickEngine; Capacity: Integer);
    destructor Destroy; override;
    function Submit(Ctxt: THttpServerRequest; const Code, Target: RawUtf8;
      Occurred: Int64): Boolean;
    function Ready: Boolean;
    function Stop: Boolean;
    function Metrics: RawUtf8;
  end;

implementation

uses
  mormot.core.os;

constructor TDeferredDispatcher.Create(Engine: TClickEngine; Capacity: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  if (Engine = nil) or (Capacity < 1) or (Capacity > 65536) then
    raise Exception.Create('Invalid deferred dispatcher');
  FEngine := Engine;
  FGate := TCriticalSection.Create;
  FReadable := TEvent.Create(nil, True, False, '');
  SetLength(FQueue, Capacity);
  Start;
  FStarted := True;
end;

destructor TDeferredDispatcher.Destroy;
begin
  if FStarted then Stop;
  FReadable.Free;
  FGate.Free;
  inherited Destroy;
end;

function TDeferredDispatcher.Submit(Ctxt: THttpServerRequest;
  const Code, Target: RawUtf8; Occurred: Int64): Boolean;
var
  Ticket: TDeferredTicket;
begin
  Result := False;
  FGate.Acquire;
  try
    // Include the in-flight response; reserve before admitting a click.
    if FClosed or (FPending >= Length(FQueue)) then
    begin
      Inc(FRejected);
      Exit;
    end;
    Ticket.Server := Ctxt.Server;
    Ticket.Handle := Ctxt.AsyncHandle;
    Ticket.Target := Target;
    QueryPerformanceMicroSeconds(Ticket.DeadlineUs);
    Inc(Ticket.DeadlineUs, 5000000);
    if not FEngine.AdmitDeferred(Code, Occurred, Ticket.Seq) then Exit;
    // Fixed-size managed record ring; admission and enqueue share the gate.
    FQueue[FTail] := Ticket;
    FTail := (FTail + 1) mod Length(FQueue);
    Inc(FQueued);
    Inc(FPending);
    Inc(FAccepted);
    if FPending > FPeak then FPeak := FPending;
    FReadable.SetEvent;
    Result := True;
  finally FGate.Release end;
end;

function TDeferredDispatcher.Take(out Ticket: TDeferredTicket): Boolean;
var
  W: TWaitResult;
begin
  Ticket := Default(TDeferredTicket);
  repeat
    FGate.Acquire;
    try
      if FQueued > 0 then
      begin
        Ticket := FQueue[FHead];
        FQueue[FHead] := Default(TDeferredTicket);
        FHead := (FHead + 1) mod Length(FQueue);
        Dec(FQueued);
        Exit(True);
      end;
      if FClosed then Exit(False);
      FReadable.ResetEvent;
    finally FGate.Release end;
    W := FReadable.WaitFor(100);
    if not (W in [wrSignaled, wrTimeout]) then
      raise Exception.Create('Deferred dispatcher wait failed');
  until False;
end;

procedure TDeferredDispatcher.Execute;
var
  Ticket: TDeferredTicket;
  NowUs, Remaining: Int64;
  TimeoutMs: Cardinal;
  EventId, Headers: RawUtf8;
  Status: Cardinal;
  Failed: Boolean;
begin
  try
    while Take(Ticket) do
    begin
      Failed := False;
      Status := 503;
      try
        QueryPerformanceMicroSeconds(NowUs);
        Remaining := Ticket.DeadlineUs - NowUs;
        TimeoutMs := 0;
        if Remaining > 0 then TimeoutMs := Cardinal((Remaining + 999) div 1000);
        Headers := 'Cache-Control: no-store';
        if FEngine.ConfirmDeferred(Ticket.Seq, TimeoutMs, EventId) then
        begin
          Status := 302;
          Headers := Headers + #13#10'X-Scale-Click-Id: ' + EventId +
            #13#10'Location: ' + Ticket.Target;
        end;
        // May block on the framework connection lock. Never retry a handle:
        // it identifies a connection, not a particular HTTP exchange.
        Ticket.Server.AsyncResponse(Ticket.Handle, '', 'text/plain; charset=utf-8',
          Status, Headers);
      except
        Failed := True;
      end;
      FGate.Acquire;
      try
        if Failed then
        begin
          Inc(FErrors);
          FClosed := True;
        end
        else if Status = 302 then Inc(FAttempt302)
        else Inc(FAttempt503);
        Dec(FPending);
      finally FGate.Release end;
      Ticket := Default(TDeferredTicket);
    end;
  except
    FGate.Acquire;
    try
      Inc(FErrors);
      FClosed := True;
    finally FGate.Release end;
  end;
end;

function TDeferredDispatcher.Ready: Boolean;
begin
  FGate.Acquire;
  try Result := not FClosed and (FErrors = 0);
  finally FGate.Release end;
end;

function TDeferredDispatcher.Stop: Boolean;
begin
  if not FJoined then
  begin
    FGate.Acquire;
    try
      FClosed := True;
      FReadable.SetEvent;
    finally FGate.Release end;
    WaitFor;
    FJoined := True;
  end;
  FGate.Acquire;
  try Result := (FPending = 0) and (FErrors = 0);
  finally FGate.Release end;
end;

function TDeferredDispatcher.Metrics: RawUtf8;
begin
  FGate.Acquire;
  try
    Result := RawUtf8('deferred_accepted ' + IntToStr(FAccepted) + #10 +
      'deferred_rejected ' + IntToStr(FRejected) + #10 +
      'deferred_pending ' + IntToStr(FPending) + #10 +
      'deferred_peak ' + IntToStr(FPeak) + #10 +
      'deferred_attempt_302 ' + IntToStr(FAttempt302) + #10 +
      'deferred_attempt_503 ' + IntToStr(FAttempt503) + #10 +
      'deferred_errors ' + IntToStr(FErrors) + #10);
  finally FGate.Release end;
end;

end.
