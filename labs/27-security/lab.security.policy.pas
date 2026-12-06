unit lab.security.policy;
{$mode delphi}{$H+}
interface
uses mormot.core.base,mormot.rest.memserver;
const
  // Password pubbliche esclusivamente per fixture effimere su loopback.
  ReaderUser:RawUtf8='lab-reader';
  ReaderPassword:RawUtf8='fixture-reader-27-only';
  OperatorUser:RawUtf8='lab-operator';
  OperatorPassword:RawUtf8='fixture-operator-27-only';
  BlockedUser:RawUtf8='lab-blocked';
  BlockedPassword:RawUtf8='fixture-blocked-27-only';
// Bootstrap eseguito solo prima dell'avvio HTTP, nessuna modifica live ACL.
procedure ConfigureSecurity(Server:TRestServerFullMemory);
implementation
uses SysUtils,mormot.orm.base,mormot.orm.core,mormot.rest.core,
  mormot.rest.server,mormot.soa.core,mormot.soa.server,
  mormot.crypt.secure,mormot.crypt.other,
  lab.security.contracts,lab.security.service;
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
function AddGroup(Server:TRestServerFullMemory;const Name:RawUtf8):TID;
var G:TAuthGroup; Rights:TOrmAccessRights;
begin
  // Nessun accesso CRUD/SQL: solo la possibilita' di invocare SOA,
  // ulteriormente limitata dalle ACL dei singoli metodi.
  FillChar(Rights,SizeOf(Rights),0);
  Rights.AllowRemoteExecute:=[reService];
  G:=TAuthGroup.Create;
  try
    G.Ident:=Name;
    G.SessionTimeout:=10;
    G.OrmAccessRights:=Rights;
    Result:=Server.Orm.Add(G,True);
    Require(Result>0,'Group creation failed');
  finally G.Free end;
end;
procedure AddUser(Server:TRestServerFullMemory;const Name,Password:RawUtf8;Group:TID);
var U:TAuthUser;
begin
  U:=TAuthUser.Create;
  try
    U.LogonName:=Name; U.DisplayName:=Name;
    // Riferimento ORM per ID, non oggetto TAuthGroup posseduto.
    U.GroupRights:=TAuthGroup(PtrUInt(Group));
    // LogonName prima di SetPassword: il formato SCRAM-like lo usa.
    // crypt.other registra il backend bcrypt nativo al bootstrap.
    U.SetPassword(Password,mcfBCryptSha256,True);
    Require((Length(U.PasswordHashHexa)>1) and
      (U.PasswordHashHexa[1]='#'),'Missing SCRAM verifier');
    Require(Server.Orm.Add(U,True)>0,'User creation failed');
  finally U.Free end;
end;
procedure ConfigureSecurity(Server:TRestServerFullMemory);
var Reader,OperatorID,Blocked:TID; F:TServiceFactoryServerAbstract;
begin
  // Impedire la creazione automatica degli utenti/gruppi demo del framework.
  Server.Server.CreateMissingTables(0,[itoNoAutoCreateGroups,itoNoAutoCreateUsers]);
  Require(not Server.Orm.TableHasRows(TAuthUser),'Unexpected preexisting users');
  Require(not Server.Orm.TableHasRows(TAuthGroup),'Unexpected preexisting groups');
  Reader:=AddGroup(Server,'LabReader');
  OperatorID:=AddGroup(Server,'LabOperator');
  Blocked:=AddGroup(Server,'LabBlocked');
  AddUser(Server,ReaderUser,ReaderPassword,Reader);
  AddUser(Server,OperatorUser,OperatorPassword,OperatorID);
  AddUser(Server,BlockedUser,BlockedPassword,Blocked);
  F:=Server.ServiceRegister(TLabSecureCounter,[TypeInfo(ILabSecureCounter)],sicShared);
  Require(F<>nil,'Service registration failed');
  F.ByPassAuthentication:=False;
  F.DenyAll;
  F.AllowByID(['ReadValue'],[Reader,OperatorID]);
  F.AllowByID(['Increment'],[OperatorID]);
  // Il gruppo Blocked puo' autenticarsi, ma nessun metodo e' autorizzato.
end;
end.
