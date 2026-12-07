unit lab.desktop.push;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, ExtCtrls,
  mormot.core.base, mormot.net.ws.core, mormot.net.ws.client;

type
  // LCL adapter only. WebSocket callbacks never touch controls directly.
  // The form owns this component; timer is only for reconnect, not polling.
  TDesktopPush = class(TComponent)
  private
    FLock: TRTLCriticalSection;
    FPort: RawUtf8;
    FClient: THttpClientWebSockets;
    FTimer: TTimer;
    FOnUpdate, FOnLost: TNotifyEvent;
    FStopping, FClosing, FQueued, FLost, FDirty: Boolean;
    procedure Incoming(Sender: TWebSocketProcess; const Frame: TWebSocketFrame);
    procedure Closed(Sender: TObject);
    procedure Signal(Lost: Boolean);
    procedure Dispatch(Data: PtrInt);
    procedure DropClient;
    procedure Retry(Sender: TObject);
  public
    constructor Create(Port: Integer; const OnUpdate, OnLost: TNotifyEvent); reintroduce;
    destructor Destroy; override;
    procedure Start;
  end;

implementation

uses mormot.net.sock;

constructor TDesktopPush.Create(Port: Integer;
  const OnUpdate, OnLost: TNotifyEvent);
begin
  inherited Create(nil);
  InitCriticalSection(FLock);
  FPort := RawUtf8(IntToStr(Port));
  FOnUpdate := OnUpdate;
  FOnLost := OnLost;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 1000;
  FTimer.OnTimer := Retry;
end;

destructor TDesktopPush.Destroy;
begin
  EnterCriticalSection(FLock);
  try
    FStopping := True;
  finally
    LeaveCriticalSection(FLock);
  end;
  if FTimer <> nil then FTimer.Enabled := False;
  DropClient; // framework stops its receiver thread
  Application.RemoveAsyncCalls(Self);
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TDesktopPush.Signal(Lost: Boolean);
begin
  EnterCriticalSection(FLock);
  try
    if FStopping or FClosing then Exit;
    if Lost then FLost := True else FDirty := True;
    if not FQueued then
    begin
      FQueued := True;
      Application.QueueAsyncCall(Dispatch, 0);
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TDesktopPush.Incoming(Sender: TWebSocketProcess;
  const Frame: TWebSocketFrame);
begin
  if (Frame.opcode = focText) and
     (Pos('{"type":"control-room.changed","revision":', string(Frame.payload)) = 1) then
    Signal(False);
end;

procedure TDesktopPush.Closed(Sender: TObject);
begin
  Signal(True);
end;

procedure TDesktopPush.Dispatch(Data: PtrInt);
var Lost, Dirty: Boolean;
begin
  EnterCriticalSection(FLock);
  try
    FQueued := False;
    if FStopping then Exit;
    Lost := FLost;
    Dirty := FDirty;
    FLost := False;
    FDirty := False;
  finally
    LeaveCriticalSection(FLock);
  end;
  if Lost then
  begin
    FTimer.Enabled := True;
    if Assigned(FOnLost) then FOnLost(Self);
  end
  else if Dirty and Assigned(FOnUpdate) then FOnUpdate(Self);
end;

procedure TDesktopPush.DropClient;
begin
  EnterCriticalSection(FLock);
  try
    FClosing := True;
  finally
    LeaveCriticalSection(FLock);
  end;
  try
    FreeAndNil(FClient);
  finally
    EnterCriticalSection(FLock);
    try
      FClosing := False;
    finally
      LeaveCriticalSection(FLock);
    end;
  end;
end;

procedure TDesktopPush.Start;
begin
  Retry(nil);
end;

procedure TDesktopPush.Retry(Sender: TObject);
var Error: RawUtf8;
begin
  FTimer.Enabled := False;
  DropClient;
  try
    FClient := THttpClientWebSockets.Open('127.0.0.1', FPort, nlTcp, 1500);
    FClient.OnWebSocketsClosed := Closed;
    Error := FClient.WebSocketsUpgrade('labroom/events', '', False, [],
      TWebSocketProtocolChat.Create('control-room.v1', 'labroom/events', Incoming));
    if Error <> '' then raise Exception.Create(string(Error));
    // Subscribe first, then reconcile authoritative state. Connection is
    // retained by FClient; only disconnect enables the retry timer again.
    if Assigned(FOnUpdate) then FOnUpdate(Self);
  except
    DropClient;
    FTimer.Enabled := True;
    if Assigned(FOnLost) then FOnLost(Self);
  end;
end;

end.
