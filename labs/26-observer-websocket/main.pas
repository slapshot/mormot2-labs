program Lab26ObserverWebsocket;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,mormot.core.base,mormot.core.os,mormot.core.interfaces,
  mormot.soa.core,mormot.soa.server,mormot.soa.client,
  mormot.rest.memserver,mormot.rest.http.server,mormot.rest.http.client,
  lab.events.contracts,lab.events.bus,lab.events.receiver;
const RootName='lab26';
type
  // Fake locale per dimostrare che il bus non dipende dal trasporto.
  TLocalSink=class(TInterfacedObject,ILabEventSink)
  public
    FailAck:Boolean;
    function OnEvent(Sequence:Integer;const Payload:RawUtf8):Integer;
  end;
function TLocalSink.OnEvent(Sequence:Integer;const Payload:RawUtf8):Integer;
begin
  if FailAck then Result:=0 else Result:=Sequence;
end;
procedure Require(B:Boolean;const S:string);
begin
  if not B then raise Exception.Create(S);
end;
procedure LocalTest(Test:TSynTestCase);
var Bus:ILabEventBus; Sinks:array[1..MaxSubscribers+1] of ILabEventSink;
    Bad:TLocalSink; Tokens:array[1..MaxSubscribers] of Integer;
    I:Integer; Rejected:Boolean;
  procedure Verify(Condition:Boolean;const Msg:string);
  begin
    if Test<>nil then Test.Check(Condition,Msg);
    if not Condition then raise Exception.Create(Msg);
  end;
begin
  Bus:=TLabEventBus.Create;
  for I:=1 to High(Sinks) do Sinks[I]:=TLocalSink.Create;
  for I:=1 to MaxSubscribers do Tokens[I]:=Bus.Subscribe(Sinks[I]);
  Rejected:=False;
  try Bus.Subscribe(Sinks[High(Sinks)])
  except on E:Exception do Rejected:=E.Message='Subscriber capacity reached' end;
  Verify(Rejected,'Capacity not enforced');
  Rejected:=False;
  try Bus.Subscribe(Sinks[1])
  except on E:Exception do Rejected:=E.Message='Duplicate subscriber' end;
  Verify(Rejected,'Duplicate not rejected');
  Verify(Bus.Unsubscribe(Tokens[1]),'Unsubscribe failed');
  Verify(not Bus.Unsubscribe(Tokens[1]),'Token reused');
  Bad:=TLocalSink.Create;
  Bad.FailAck:=True;
  Sinks[High(Sinks)]:=Bad;
  Bus.Subscribe(Sinks[High(Sinks)]);
  Verify(Bus.Publish(1,EventPayload)=MaxSubscribers-1,'Failure isolation');
  Verify(Bus.SubscriberCount=MaxSubscribers-1,'Failed sink retained');
  Bus:=nil;
  WriteLn('LOCAL_OK');
end;
type
  TObserverTests=class(TSynTestCase)
  published
    procedure LocalBus;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Observer;
  end;
procedure TObserverTests.LocalBus;
begin LocalTest(Self) end;
procedure TLabSuite.Observer;
begin AddCase(TObserverTests) end;
procedure Serve(Port:Integer);
var Server:TRestServerFullMemory; Http:TRestHttpServer; Command:string;
begin
  Server:=TRestServerFullMemory.CreateWithOwnModel([],False,RootName);
  try
    // Factory sicShared: un solo registry per server, lock nel bus.
    Server.ServiceRegister(TLabEventBus,[TypeInfo(ILabEventBus)],sicShared).
      ByPassAuthentication:=True;
    (Server.Services as TServiceContainerServer).CallbackOptions:=
      [coRaiseExceptionIfReleasedByClient];
    Http:=TRestHttpServer.Create(RawUtf8('127.0.0.1:'+IntToStr(Port)),
      [Server],'+',useBidirAsync,4);
    try
      // Solo loopback, nessun segreto o cifratura. Stesse opzioni client/server.
      Http.WebSocketsEnable(Server,'',False,[]);
      WriteLn('READY Lab 26'); Flush(Output);
      ReadLn(Command);
    finally Http.Free end;
  finally Server.Free end;
end;
procedure Listen(Client:TRestHttpClientWebsockets;const Bus:ILabEventBus);
var Receiver:TLabEventReceiver; Sink:ILabEventSink; Token,Count:Integer;
    Sum:Int64; Command:string;
begin
  Receiver:=TLabEventReceiver.Create(Client,ILabEventSink);
  Sink:=Receiver;
  Token:=Bus.Subscribe(Sink);
  try
    WriteLn('SUBSCRIBED ',Token); Flush(Output);
    // Il main attende su stdin mentre il thread WS gestisce gli eventi.
    repeat
      ReadLn(Command);
      if Command='snapshot' then
      begin
        Require(Sink<>nil,'Released receiver');
        Receiver.Snapshot(Count,Sum);
        WriteLn('RECEIVED ',Count,' ',Sum); Flush(Output);
      end
      else if Command='release' then
      begin
        // Il socket resta aperto: isoliamo CallbackReleased dalla disconnessione.
        Sink:=nil; Receiver:=nil; Token:=0;
        WriteLn('RELEASED'); Flush(Output);
      end
      else if Command='stop' then Break
      else raise Exception.Create('Invalid listener command');
    until Eof(Input);
  finally
    try
      if Token<>0 then Require(Bus.Unsubscribe(Token),'Unsubscribe failed');
    finally Sink:=nil end;
  end;
end;
procedure Publish(const Bus:ILabEventBus;N,Expected:Integer);
var I,Got:Integer; Acks,Started,Stopped:Int64;
begin
  Require(Bus.SubscriberCount=Expected,'Unexpected initial subscriber count');
  Acks:=0;
  QueryPerformanceMicroSeconds(Started);
  for I:=1 to N do
  begin
    Got:=Bus.Publish(I,EventPayload);
    Require(Got=Expected,'Missing acknowledgement');
    Inc(Acks,Got);
  end;
  QueryPerformanceMicroSeconds(Stopped);
  WriteLn('EVENTS ',N);
  WriteLn('ACKS ',Acks);
  WriteLn('ELAPSED_US ',Stopped-Started);
end;
procedure WaitCount(const Bus:ILabEventBus;Expected:Integer);
var Deadline:Int64;
begin
  // Polling di controllo del test, non polling per ricevere eventi.
  Deadline:=mormot.core.os.GetTickCount64+10000;
  while Bus.SubscriberCount<>Expected do
  begin
    Require(mormot.core.os.GetTickCount64<Deadline,'Subscriber cleanup timeout');
    Sleep(20);
  end;
  WriteLn('SUBSCRIBERS ',Expected);
end;
procedure ClientRun(Port:Integer;const Action:string;N,Expected:Integer);
var Client:TRestHttpClientWebsockets; Bus:ILabEventBus;
begin
  Client:=TRestHttpClientWebsockets.CreateWithOwnModel('127.0.0.1',
    RawUtf8(IntToStr(Port)),RootName,False,'','',5000,5000,5000);
  try
    Client.RetryOnceOnTimeout:=False;
    Require(Client.WebSocketsUpgrade('',False,[])='','WebSocket upgrade failed');
    Require(Client.ServerTimeStampSynchronize,'Server unavailable');
    Require(Client.ServiceRegister([TypeInfo(ILabEventBus)],sicShared),'Service registration failed');
    Require(Client.Services.Resolve(ILabEventBus,Bus),'Resolve failed');
    if Action='listen' then Listen(Client,Bus)
    else if Action='publish' then Publish(Bus,N,Expected)
    else if Action='count' then WaitCount(Bus,Expected)
    else raise Exception.Create('Invalid client mode');
  finally Bus:=nil; Client.Free end;
end;
function Run:Integer;
var Action:string; Port,N,Expected:Integer;
begin
  Result:=2;
  if ParamCount<1 then Exit;
  Action:=ParamStr(1);
  try
    if (Action='local') and (ParamCount=1) then LocalTest(nil)
    else
    begin
      if (ParamCount<2) or not TryStrToInt(ParamStr(2),Port) or
        (Port<1024) or (Port>65535) then Exit;
      N:=0; Expected:=0;
      if (Action='serve') and (ParamCount=2) then Serve(Port)
      else if (Action='listen') and (ParamCount=2) then ClientRun(Port,Action,N,Expected)
      else if (Action='count') and (ParamCount=3) then
      begin
        if not TryStrToInt(ParamStr(3),Expected) or (Expected<0) or
          (Expected>MaxSubscribers) then Exit;
        ClientRun(Port,Action,N,Expected);
      end
      else if (Action='publish') and (ParamCount=4) then
      begin
        if not TryStrToInt(ParamStr(3),N) or (N<1) or (N>10000) or
          not TryStrToInt(ParamStr(4),Expected) or (Expected<0) or
          (Expected>MaxSubscribers) then Exit;
        ClientRun(Port,Action,N,Expected);
      end
      else Exit;
    end;
    WriteLn('PASS Lab 26'); Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 26 - observer')
  else ExitCode:=Run;
end.
