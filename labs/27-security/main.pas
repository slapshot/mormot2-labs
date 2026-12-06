program Lab27Security;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,mormot.core.base,mormot.core.os,mormot.core.interfaces,
  mormot.soa.core,mormot.soa.client,mormot.soa.server,
  mormot.rest.core,mormot.rest.server,mormot.rest.memserver,
  mormot.rest.http.server,mormot.rest.http.client,
  lab.security.contracts,lab.security.policy,lab.security.service;
const
  RootName='lab27';
  ServicePath='lab27/LabSecureCounter.';
type ELabAssertion=class(Exception);
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise ELabAssertion.Create(Msg);
end;
procedure Serve(Port:Integer);
var Server:TRestServerFullMemory; Http:TRestHttpServer; Command:string;
begin
  Server:=TRestServerFullMemory.CreateWithOwnModel([],True,RootName);
  try
    // Nessuna esposizione diretta delle tabelle auth; nessun account demo.
    Server.Options:=Server.Options+[rsoNoTableURI,rsoNoUnknownUserResponse];
    ConfigureSecurity(Server);
    Http:=TRestHttpServer.Create(RawUtf8('127.0.0.1:'+IntToStr(Port)),
      [Server],'+',useHttpSocket,4);
    try
      WriteLn('READY Lab 27'); Flush(Output);
      ReadLn(Command);
    finally Http.Free end;
  finally Server.Free end;
end;
procedure Login(Client:TRestHttpClientSocket;const Name,Password:RawUtf8);
begin
  Require(Client.SetUser(Name,Password),'Login failed');
  Require((Client.SessionID>1) and (Client.SessionUser<>nil),'Missing session');
  Require(Client.SessionUser.LogonName=Name,'Wrong session identity');
end;
function Resolve(Client:TRestHttpClientSocket):ILabSecureCounter;
begin
  // Una factory per client: riutilizzarla dopo un cambio di sessione.
  if Client.Services.Info(ILabSecureCounter)=nil then
    Require(Client.ServiceRegister([TypeInfo(ILabSecureCounter)],sicShared),'Registration failed');
  Require(Client.Services.Resolve(ILabSecureCounter,Result),'Resolve failed');
end;
function RawStatus(Client:TRestHttpClientSocket;const Method:RawUtf8):Integer;
var Body,Head,Response:RawUtf8;
begin
  // Bypass del proxy, NON dell'autenticazione: la richiesta viene firmata
  // da Uri se esiste una sessione. Verifica la policy lato server.
  Body:='[]'; Head:='Content-Type: application/json';
  Result:=Client.Uri(ServicePath+Method,'POST',@Response,@Head,@Body);
end;
procedure ExpectStatus(Client:TRestHttpClientSocket;const Method:RawUtf8;Expected:Integer);
var Status:Integer;
begin
  Status:=RawStatus(Client,Method);
  Require(Status=Expected,'Unexpected status '+IntToStr(Status)+
    ' expected '+IntToStr(Expected)+' for '+string(Method));
end;
procedure Credentials(Client:TRestHttpClientSocket);
begin
  ExpectStatus(Client,'ReadValue',403);
  ExpectStatus(Client,'Increment',403);
  Require(not Client.SetUser(ReaderUser,'wrong-fixture-password'),'Wrong password accepted');
  Require(Client.SessionUser=nil,'Unexpected session');
  ExpectStatus(Client,'Increment',403);
  Require(not Client.SetUser('missing-fixture-user','wrong-fixture-password'),'Unknown user accepted');
  Require(not Client.SetUser('Admin','synopse'),'Default account accepted');
  Require(not Client.SetUser('User','synopse'),'Default account accepted');
  Require(not Client.SetUser('Supervisor','synopse'),'Default account accepted');
  Login(Client,OperatorUser,OperatorPassword);
  ExpectStatus(Client,'ReadValue',200);
  WriteLn('CREDENTIALS_OK');
end;
procedure Roles(Client:TRestHttpClientSocket);
var S:ILabSecureCounter; Status:Integer; Response:RawUtf8;
begin
  Login(Client,OperatorUser,OperatorPassword);
  S:=Resolve(Client);
  Require(S.ReadValue=0,'Wrong initial counter');
  Require(S.Increment=1,'Operator write failed');
  S:=nil; Client.SessionClose;
  Login(Client,ReaderUser,ReaderPassword);
  // L'accesso negato e' 405 nel routing SOA del pin (non 403).
  ExpectStatus(Client,'ReadValue',200);
  ExpectStatus(Client,'Increment',405);
  Status:=Client.Uri(RootName+'/AuthUser','GET',@Response);
  Require((Status=400) or (Status=403) or (Status=404) or (Status=405),
    'Auth table exposed');
  S:=Resolve(Client);
  Require(S.ReadValue=1,'Denied operation altered state');
  S:=nil; Client.SessionClose;
  Login(Client,BlockedUser,BlockedPassword);
  ExpectStatus(Client,'ReadValue',405);
  ExpectStatus(Client,'Increment',405);
  Client.SessionClose;
  Login(Client,OperatorUser,OperatorPassword);
  S:=Resolve(Client);
  Require(S.ReadValue=1,'Denied operation altered state');
  S:=nil;
  WriteLn('ROLES_OK');
end;
procedure Logout(Client:TRestHttpClientSocket);
var S:ILabSecureCounter;
begin
  Login(Client,OperatorUser,OperatorPassword);
  S:=Resolve(Client);
  Require(S.Increment=1,'Write failed');
  S:=nil;
  Client.SessionClose;
  Require(Client.SessionUser=nil,'Session not cleared');
  ExpectStatus(Client,'ReadValue',403);
  ExpectStatus(Client,'Increment',403);
  Login(Client,OperatorUser,OperatorPassword);
  S:=Resolve(Client);
  Require(S.ReadValue=1,'Unauthenticated write altered state');
  S:=nil;
  WriteLn('LOGOUT_OK');
end;
procedure Bench(Client:TRestHttpClientSocket;N:Integer);
var S:ILabSecureCounter; I:Integer; A,B,LoginUs,Sum:Int64;
begin
  // Separare il costo di login (incluso handshake) da quello delle chiamate.
  QueryPerformanceMicroSeconds(A);
  Login(Client,OperatorUser,OperatorPassword);
  QueryPerformanceMicroSeconds(B); LoginUs:=B-A;
  S:=Resolve(Client);
  Require(S.Increment=1,'Warmup failed');
  Sum:=0;
  QueryPerformanceMicroSeconds(A);
  for I:=1 to N do
  begin
    Require(S.ReadValue=1,'Read mismatch');
    Inc(Sum);
  end;
  QueryPerformanceMicroSeconds(B);
  WriteLn('LOGIN_US ',LoginUs);
  WriteLn('CALLS ',N);
  WriteLn('CHECKSUM ',Sum);
  WriteLn('ELAPSED_US ',B-A);
  S:=nil;
end;
procedure RunClient(Port:Integer;const Action:string;N:Integer);
var Client:TRestHttpClientSocket;
begin
  Client:=TRestHttpClientSocket.CreateWithOwnModel('127.0.0.1',
    RawUtf8(IntToStr(Port)),RootName,False,'','',5000,5000,5000);
  try
    // Nessun retry implicito di richieste potenzialmente mutanti.
    Client.RetryOnceOnTimeout:=False;
    Client.MaximumAuthentificationRetry:=0;
    if Action='credentials' then Credentials(Client)
    else if Action='roles' then Roles(Client)
    else if Action='logout' then Logout(Client)
    else if Action='bench' then Bench(Client,N)
    else raise Exception.Create('Invalid action');
  finally Client.Free end;
end;
type
  TSecurityTests=class(TSynTestCase)
  published
    procedure ServiceState;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Security;
  end;
procedure TSecurityTests.ServiceState;
var S:ILabSecureCounter;
begin
  S:=TLabSecureCounter.Create;
  Check(S.ReadValue=0,'Initially empty');
  Check(S.Increment=1,'Increment');
  Check(S.Increment=2,'Second increment');
  Check(S.ReadValue=2,'Read is non-mutating');
  S:=nil;
end;
procedure TLabSuite.Security;
begin AddCase(TSecurityTests) end;
function Run:Integer;
var Action:string; Port,N:Integer;
begin
  Result:=2;
  if (ParamCount<2) or not TryStrToInt(ParamStr(2),Port) or
    (Port<1024) or (Port>65535) then Exit;
  Action:=ParamStr(1);
  try
    if (Action='serve') and (ParamCount=2) then Serve(Port)
    else if (Action='bench') and (ParamCount=3) then
    begin
      if not TryStrToInt(ParamStr(3),N) or (N<1) or (N>10000) then Exit;
      RunClient(Port,Action,N);
    end
    else if ((Action='credentials') or (Action='roles') or (Action='logout')) and
      (ParamCount=2) then RunClient(Port,Action,0)
    else Exit;
    WriteLn('PASS Lab 27'); Result:=0;
  except
    on E:ELabAssertion do
      begin WriteLn(StdErr,'FAIL ',E.Message); Result:=1 end;
    on E:Exception do
      // Le eccezioni upstream possono contenere richieste firmate: non loggarle.
      begin WriteLn(StdErr,'FAIL ',E.ClassName); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 27 - service state')
  else ExitCode:=Run;
end.
