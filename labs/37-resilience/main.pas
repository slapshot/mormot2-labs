program Lab37Resilience;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.test, lab.native.runner, mormot.core.base, mormot.core.os, mormot.core.perf,
  mormot.net.sock, mormot.net.client;

type
  // Policy single-thread per endpoint; tempo virtuale iniettato dal test.
  TCircuitState = (csClosed, csOpen, csHalfOpen);
  TCircuit = class
  private
    FState: TCircuitState;
    FFailures: Integer;
    FUntil: Int64;
  public
    function Allow(NowMs: Int64): Boolean;
    procedure Complete(Success: Boolean; NowMs: Int64);
  end;

function TCircuit.Allow(NowMs: Int64): Boolean;
begin
  if FState = csOpen then
  begin
    if NowMs < FUntil then Exit(False);
    FState := csHalfOpen;
  end
  else if FState = csHalfOpen then Exit(False);
  Result := True;
end;

procedure TCircuit.Complete(Success: Boolean; NowMs: Int64);
begin
  if Success then
  begin FFailures := 0; FState := csClosed end
  else
  begin
    Inc(FFailures);
    if (FState = csHalfOpen) or (FFailures >= 2) then
    begin FState := csOpen; FUntil := NowMs + 1000 end;
  end;
end;

procedure Require(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg) end;

function Call(Port: Integer; const Path, Method: RawUtf8; var Attempts: Integer;
  AllowRetry: Boolean): Integer;
var C: THttpClientSocket; I, Limit: Integer;
begin
  // Solo GET: mai retry POST senza contratto di idempotenza.
  Limit := 1;
  if AllowRetry and (Method = 'GET') then Limit := 3;
  Result := 666;
  for I := 1 to Limit do
  begin
    Inc(Attempts);
    C := nil;
    try
      try
        C := THttpClientSocket.Open('127.0.0.1', RawUtf8(IntToStr(Port)),
          nlTcp, 500, False, nil, nil);
        C.RedirectMax := 0;
        C.ReceiveTimeout := 100;
        C.SendTimeout := 100;
        // AsRetry=True disabilita il retry trasparente di RequestInternal.
        Result := C.Request(Path, Method, 0, '', '', '', True);
      except on E: ENetSock do Result := 666 end;
    finally C.Free end;
    // Solo 503/timeout/errore trasporto, niente 4xx o redirect.
    if not ((Result = 503) or (Result = 666) or (Result = 408)) then Exit;
    if I < Limit then Sleep(2 * I); // backoff limitato, senza jitter in fixture
  end;
end;

procedure Run(Port, N: Integer; const Mode: string);
var B: TCircuit; I, A, Accepted, Blocked, Status: Integer;
    NowMs: Int64; T: TPrecisionTimer;
    Path, Method: RawUtf8;
begin
  A := 0; Accepted := 0; Blocked := 0;
  B := TCircuit.Create;
  try
    T.Start;
    for I := 1 to N do
    begin
      if Mode = 'success' then
      begin
        Status := Call(Port, '/ok', 'GET', A, True);
        Require(Status = 200, 'Success expected'); Inc(Accepted);
      end
      else if Mode = 'retry' then
      begin
        Path := '/retry/' + RawUtf8(IntToStr(I));
        Status := Call(Port, Path, 'GET', A, True);
        Require(Status = 200, 'Retry exhausted'); Inc(Accepted);
      end
      else if Mode = 'post' then
      begin
        Method := 'POST';
        Status := Call(Port, '/post', Method, A, True);
        Require(Status = 503, 'POST status'); // una sola richiesta, oracle esterno
      end
      else if Mode = 'timeout' then
      begin
        Status := Call(Port, '/slow', 'GET', A, False);
        Require((Status = 666) or (Status = 408), 'Timeout expected');
      end
      else if (Mode = 'circuit') or (Mode = 'reopen') then
      begin
        NowMs := Int64(I) * 3000;
        // Due fallimenti terminali; terza richiesta locale respinta.
        Require(B.Allow(NowMs), 'Closed #1');
        Status := Call(Port, '/fail', 'GET', A, False);
        Require(Status = 503, 'Failure #1'); B.Complete(False, NowMs);
        Require(B.Allow(NowMs), 'Closed #2');
        Status := Call(Port, '/fail', 'GET', A, False);
        Require(Status = 503, 'Failure #2'); B.Complete(False, NowMs);
        Require(not B.Allow(NowMs+999), 'Open must block'); Inc(Blocked);
        Require(B.Allow(NowMs+1000), 'Half open probe');
        Require(not B.Allow(NowMs+1000), 'One probe only'); Inc(Blocked);
        if Mode = 'reopen' then
        begin
          Status := Call(Port, '/fail', 'GET', A, False);
          Require(Status = 503, 'Probe failure'); B.Complete(False, NowMs+1000);
          Require(not B.Allow(NowMs+1999), 'Reopened'); Inc(Blocked);
          Require(B.Allow(NowMs+2000), 'Second probe');
          Inc(NowMs, 1000);
        end;
        Status := Call(Port, '/ok', 'GET', A, False);
        Require(Status = 200, 'Probe'); B.Complete(True, NowMs+1000);
        Require(B.Allow(NowMs+1001), 'Closed after recovery');
        Inc(Accepted);
      end
      else if Mode = 'terminal' then
      begin
        Status := Call(Port, '/missing', 'GET', A, True);
        Require(Status = 404, '404 expected');
      end
      else raise Exception.Create('Mode');
    end;
    WriteLn('ELAPSED_US ', T.StopInMicroSec);
    WriteLn('ATTEMPTS ', A); WriteLn('ACCEPTED ', Accepted);
    WriteLn('BLOCKED ', Blocked);
  finally B.Free end;
end;

type
  TResilienceTests=class(TSynTestCase)
  published
    procedure Circuit;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Resilience;
  end;
procedure TResilienceTests.Circuit;
var B:TCircuit;
begin
  B:=TCircuit.Create;
  try
    Check(B.Allow(0),'Initially closed'); B.Complete(False,0);
    Check(B.Allow(1),'First failure remains closed'); B.Complete(False,1);
    Check(not B.Allow(1000),'Open blocks');
    Check(B.Allow(1001),'Half-open probe');
    Check(not B.Allow(1001),'One probe only'); B.Complete(False,1001);
    Check(not B.Allow(2000),'Reopened'); Check(B.Allow(2001),'Second probe');
    B.Complete(True,2001); Check(B.Allow(2002),'Recovered');
  finally B.Free end;
end;
procedure TLabSuite.Resilience;
begin AddCase(TResilienceTests) end;
var Port, N: Integer;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 37 - resilience'); Exit end;
  ExitCode := 2;
  if (ParamCount = 3) and TryStrToInt(ParamStr(2), Port) and
     TryStrToInt(ParamStr(3), N) and (Port >= 1024) and
     (Port <= 65535) and (N >= 1) and (N <= 1000) then
  try
    Run(Port, N, ParamStr(1));
    WriteLn('PASS Lab 37'); ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode := 1 end;
  end;
end.
