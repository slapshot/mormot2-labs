unit lab.control.push;

{$mode delphi}{$H+}

interface

uses
  SysUtils, mormot.core.base, mormot.net.ws.core, mormot.net.ws.async,
  lab.control.contracts;

type
  // Observer adapter. The application owns only IControlRoomEvents.
  // This lab registers a single raw WS protocol, not mORMot SOA protocols.
  // The borrowed server is detached before destruction.
  TControlRoomPush = class(TInterfacedObject, IControlRoomEvents)
  private
    FLock: TRTLCriticalSection;
    FServer: TWebSocketAsyncServer;
    procedure Incoming(Sender: TWebSocketProcess; const Frame: TWebSocketFrame);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Attach(Server: TWebSocketAsyncServer);
    procedure Detach;
    procedure Changed(const Event: TControlRoomChanged);
  end;

implementation

constructor TControlRoomPush.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;

destructor TControlRoomPush.Destroy;
begin
  Detach;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TControlRoomPush.Attach(Server: TWebSocketAsyncServer);
var Proto: TWebSocketProtocolChat;
begin
  if Server = nil then raise Exception.Create('Missing WS server');
  EnterCriticalSection(FLock);
  try
    if FServer <> nil then raise Exception.Create('Already attached');
    Proto := TWebSocketProtocolChat.Create('control-room.v1', 'labroom/events', Incoming);
    if not Server.WebSocketProtocols.Add(Proto) then
    begin
      Proto.Free;
      raise Exception.Create('WS protocol registration failed');
    end;
    FServer := Server;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TControlRoomPush.Detach;
begin
  EnterCriticalSection(FLock);
  try
    FServer := nil;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TControlRoomPush.Incoming(Sender: TWebSocketProcess;
  const Frame: TWebSocketFrame);
begin
  // No incoming command path. Clients use the existing HTTP POST API.
  // The initial/reconnect snapshot is fetched by each client.
end;

procedure TControlRoomPush.Changed(const Event: TControlRoomChanged);
var Frame: TWebSocketFrame;
begin
  Frame.opcode := focText;
  Frame.content := [];
  Frame.tix := 0;
  Frame.payload := '{"type":"control-room.changed","revision":' +
    RawUtf8(IntToStr(Event.Revision)) + '}';
  EnterCriticalSection(FLock);
  try
    if FServer <> nil then
      try
        // Raw protocol only. Best-effort notification, no durable delivery.
        // Finite per-connection wait; no domain lock held.
        FServer.WebSocketBroadcast(Frame, nil, 100);
      except
        on E: Exception do
          WriteLn(StdErr, 'Push failure: ', E.ClassName, ': ', E.Message);
      end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

end.
