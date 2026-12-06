program Lab25InterfaceSoa;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,mormot.core.base,mormot.core.os,mormot.core.interfaces,
  mormot.soa.core,mormot.soa.client,mormot.soa.server,
  mormot.rest.memserver,mormot.rest.http.server,mormot.rest.http.client,
  lab.soa.contracts,lab.soa.service;
const RootName='lab25';
procedure Require(B:Boolean;const S:string);
begin
  if not B then raise Exception.Create(S);
end;
function InstanceMode(const S:string):TServiceInstanceImplementation;
begin
  if S='single' then Result:=sicSingle
  else if S='shared' then Result:=sicShared
  else raise Exception.Create('Invalid instance mode');
end;
procedure Serve(Port:Integer;Mode:TServiceInstanceImplementation);
var Server:TRestServerFullMemory; Http:TRestHttpServer; Command:string;
begin
  // Solo SOA in memoria; nessuna libreria SQLite, autenticazione o DB.
  Server:=TRestServerFullMemory.CreateWithOwnModel([],False,RootName);
  try
    Require(Server.ServiceRegister(TLabCalculator,[TypeInfo(ILabCalculator)],Mode)<>nil,
      'Service registration failed');
    Http:=TRestHttpServer.Create(RawUtf8('127.0.0.1:'+IntToStr(Port)),[Server],
      '+',useHttpSocket,4);
    try
      WriteLn('READY Lab 25'); Flush(Output);
      ReadLn(Command);
    finally Http.Free end;
  finally Server.Free end;
end;
procedure Verify(const S:ILabCalculator;Mode:TServiceInstanceImplementation);
var Rejected:Boolean; V:RawUtf8; A,B:Integer;
begin
  Require(S.Add(3000000000,4000000000)=7000000000,'Int64 mismatch');
  V:='caff'#$C3#$A8+' "'+#10+'\';
  Require(RawByteString(S.Echo(V))=RawByteString(V),'UTF8 roundtrip mismatch');
  Require(S.Divide(20,4)=5,'Divide mismatch');
  Rejected:=False;
  try S.Divide(20,0)
  except on E:Exception do Rejected:=True end;
  Require(Rejected,'Expected service exception');
  Require(S.Add(20,22)=42,'Call after exception failed');
  A:=S.Next; B:=S.Next;
  if Mode=sicSingle then Require((A=1) and (B=1),'sicSingle state leaked')
  else Require((A=1) and (B=2),'sicShared state missing');
  WriteLn('VERIFY_OK');
end;
procedure Bench(const S:ILabCalculator;N:Integer);
var I:Integer; Sum,Started,Stopped,V:Int64;
begin
  Require(S.Add(1,2)=3,'Warmup failed');
  Sum:=0;
  QueryPerformanceMicroSeconds(Started);
  for I:=1 to N do
  begin
    V:=S.Add(I,7);
    Require(V=Int64(I)+7,'Add mismatch');
    Inc(Sum,V);
  end;
  QueryPerformanceMicroSeconds(Stopped);
  WriteLn('CALLS ',N);
  WriteLn('CHECKSUM ',Sum);
  WriteLn('ELAPSED_US ',Stopped-Started);
end;
procedure CountCalls(const S:ILabCalculator;N:Integer);
var I:Integer;
begin
  for I:=1 to N do WriteLn('COUNT ',S.Next);
end;
procedure ClientRun(Port:Integer;Mode:TServiceInstanceImplementation;
  const Action:string;N:Integer);
var Client:TRestHttpClientSocket; S:ILabCalculator;
begin
  // Il proxy deve essere rilasciato prima del trasporto che lo ha creato.
  Client:=TRestHttpClientSocket.CreateWithOwnModel('127.0.0.1',
    RawUtf8(IntToStr(Port)),RootName,False,'','',5000,5000,5000);
  try
    Require(Client.ServiceRegister([TypeInfo(ILabCalculator)],Mode),'Client registration failed');
    Require(Client.Services.Resolve(ILabCalculator,S),'Resolve failed');
    if Action='verify' then Verify(S,Mode)
    else if Action='bench' then Bench(S,N)
    else if Action='count' then CountCalls(S,N)
    else raise Exception.Create('Unknown action');
  finally S:=nil; Client.Free end;
end;
type
  TCalculatorTests=class(TSynTestCase)
  published
    procedure DirectContract;
    procedure FailureRecovery;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Services;
  end;
procedure TCalculatorTests.DirectContract;
var A,B:ILabCalculator; V:RawUtf8;
begin
  A:=TLabCalculator.Create; B:=TLabCalculator.Create;
  Check(A.Add(3000000000,4000000000)=7000000000,'64-bit sum');
  V:='caff'#$C3#$A8+' "'+#10;
  Check(RawByteString(A.Echo(V))=RawByteString(V),'UTF8 preserved');
  Check(A.Divide(20,4)=5,'Division');
  Check(A.Next=1,'First state');
  Check(A.Next=2,'Retained state');
  Check(B.Next=1,'Independent instance');
end;
procedure TCalculatorTests.FailureRecovery;
var A:ILabCalculator; Raised:Boolean;
begin
  A:=TLabCalculator.Create;
  Raised:=False;
  try A.Divide(1,0) except on E:Exception do Raised:=E.Message='Division by zero' end;
  Check(Raised,'Divide by zero');
  Raised:=False;
  try A.Add(High(Int64),1) except on E:Exception do Raised:=E.Message='Addition overflow' end;
  Check(Raised,'Overflow rejected');
  Check(A.Add(20,22)=42,'Recovery');
end;
procedure TLabSuite.Services;
begin AddCase(TCalculatorTests) end;

function Run:Integer;
var Action:string; Port,N:Integer; Mode:TServiceInstanceImplementation; S:ILabCalculator;
begin
  Result:=2;
  if ParamCount<1 then Exit;
  Action:=ParamStr(1);
  try
    if Action='direct' then
    begin
      if (ParamCount<>2) or not TryStrToInt(ParamStr(2),N) or
        (N<1) or (N>1000000) then Exit;
      S:=TLabCalculator.Create;
      Bench(S,N);
      S:=nil;
    end
    else
    begin
      if (ParamCount<3) or not TryStrToInt(ParamStr(2),Port) or
        (Port<1024) or (Port>65535) then Exit;
      Mode:=InstanceMode(ParamStr(3));
      if (Action='serve') and (ParamCount=3) then Serve(Port,Mode)
      else if (Action='verify') and (ParamCount=3) then ClientRun(Port,Mode,Action,0)
      else if ((Action='bench') or (Action='count')) and (ParamCount=4) then
      begin
        if not TryStrToInt(ParamStr(4),N) or (N<1) or (N>1000000) then Exit;
        ClientRun(Port,Mode,Action,N);
      end
      else Exit;
    end;
    WriteLn('PASS Lab 25'); Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 25 - native regression')
  else ExitCode:=Run;
end.
