program Lab34WebsocketAsync;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.base, mormot.core.os,
  mormot.net.http, mormot.net.ws.core, mormot.net.ws.async;

type
  TEcho = class
  private
    FFrames: Integer;
    FBytes: Int64;
    FLock: TRTLCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Incoming(Sender: TWebSocketProcess; const Frame: TWebSocketFrame);
    property Frames: Integer read FFrames;
    property Bytes: Int64 read FBytes;
  end;

constructor TEcho.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;

destructor TEcho.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TEcho.Incoming(Sender: TWebSocketProcess; const Frame: TWebSocketFrame);
begin
  if not (Frame.opcode in [focText, focBinary]) then Exit;
  // Contratto applicativo: solo echo di fixture, massimo 64 KiB per messaggio.
  // Non e' un limite del parser del framework o della coda di trasporto.
  if Length(Frame.payload) > 65536 then Exit;
  Sender.SendFrameAsync(Frame);
  EnterCriticalSection(FLock);
  try
    Inc(FFrames);
    Inc(FBytes, Length(Frame.payload));
  finally LeaveCriticalSection(FLock) end;
end;

procedure Serve(Port, Threads: Integer);
var Server: TWebSocketAsyncServer; Echo: TEcho;
    Proto: TWebSocketProtocolChat; Command: string;
begin
  Echo := TEcho.Create;
  try
    Server := TWebSocketAsyncServer.Create(
      RawUtf8('127.0.0.1:' + IntToStr(Port)), nil, nil, 'lab34', Threads);
    try
      Proto := TWebSocketProtocolChat.Create('lab34', 'echo', Echo.Incoming);
      if not Server.WebSocketProtocols.Add(Proto) then
      begin
        Proto.Free;
        raise Exception.Create('Protocol registration');
      end;
      Server.WaitStarted(10);
      WriteLn('READY Lab 34'); Flush(Output);
      ReadLn(Command);
      if Command <> 'stop' then raise Exception.Create('Stop expected');
    finally Server.Free end;
    // Callback borrowed: server e protocolli gia' distrutti.
    WriteLn('FRAMES ', Echo.Frames);
    WriteLn('BYTES ', Echo.Bytes);
  finally Echo.Free end;
end;

var Port, Threads: Integer;
begin
  ExitCode := 2;
  if (ParamCount = 2) and TryStrToInt(ParamStr(1), Port) and
     TryStrToInt(ParamStr(2), Threads) and (Port >= 1024) and
     (Port <= 65535) and (Threads >= 1) and (Threads <= 8) then
  try
    Serve(Port, Threads);
    WriteLn('PASS Lab 34'); ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode := 1 end;
  end;
end.
