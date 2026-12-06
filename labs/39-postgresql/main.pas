program Lab39PostgreSQL;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.base,mormot.core.os,mormot.db.sql,
  mormot.db.sql.postgres,mormot.db.raw.sqlite3.static,
  mormot.orm.core,mormot.orm.sql,mormot.rest.sqlite3;
type
  // Mapping dimostrativo della tabella esterna, non BOM di produzione.
  TOrmLab39Monitor=class(TOrm)
  private FRevision:Int64; FHealth:Integer;
  published
    property Revision:Int64 read FRevision write FRevision;
    property Health:Integer read FHealth write FHealth;
  end;
procedure Require(B:Boolean; const Msg:string);
begin if not B then raise Exception.Create(Msg) end;
function Exec(C:TSqlDBConnection;const SQL:RawUtf8;const Args:array of Int64):Integer;
var S:TSqlDBStatement; I:Integer;
begin
  // Statement posseduto dal chiamante e non dal pool; connessione borrowed.
  S:=C.NewStatement;
  try
    S.Prepare(SQL,False);
    for I:=0 to High(Args) do S.Bind(I+1,Args[I]);
    S.ExecutePrepared;
    Result:=S.UpdateCount;
  finally S.Free end;
end;
function Scalar(C:TSqlDBConnection;const SQL:RawUtf8;const Args:array of Int64):Int64;
var S:TSqlDBStatement; I:Integer;
begin
  S:=C.NewStatement;
  try
    S.Prepare(SQL,True);
    for I:=0 to High(Args) do S.Bind(I+1,Args[I]);
    S.ExecutePrepared;
    Require(S.Step,'Missing scalar'); Require(not S.ColumnNull(0),'Null scalar');
    Result:=S.ColumnInt(0);
    Require(not S.Step,'Extra scalar row');
  finally S.Free end;
end;
procedure CheckState(C:TSqlDBConnection; ID,Rev,Health:Int64);
begin
  Require(Scalar(C,'select count(*) from lab39_monitor where id=? and revision=? and health=?',[ID,Rev,Health])=1,'State mismatch');
end;
function Cas(C:TSqlDBConnection;ID,Rev,Health:Int64):Boolean;
var N:Integer;
begin
  // Nessun retry implicito; zero righe = revisione obsoleta.
  Require(C.InTransaction,'CAS outside transaction');
  N:=Exec(C,'update lab39_monitor set revision=revision+1, health=? where id=? and revision=?',[Health,ID,Rev]);
  Require((N=0) or (N=1),'CAS cardinality');
  Result:=N=1;
  if Result then
    Require(Exec(C,'insert into lab39_transition(monitor_key,revision,health) values (?,?,?)',[ID,Rev+1,Health])=1,'Journal insert failed');
end;
procedure CheckTypes(C:TSqlDBConnection);
var S:TSqlDBStatement; U:RawUtf8;
begin
  // Byte UTF-8 espliciti: indipendente da code page sorgente.
  U:='caff'+#$C3+#$A8+' '' ?';
  S:=C.NewStatement;
  try
    S.Prepare('select cast(? as bigint),cast(? as text),cast(? as text)',True);
    S.Bind(1,Int64(4294967297)); S.BindTextU(2,U); S.BindNull(3);
    S.ExecutePrepared;
    Require(S.Step,'Missing typed result');
    Require((S.ColumnInt(0)=4294967297) and (S.ColumnUtf8(1)=U) and S.ColumnNull(2),'Typed binding mismatch');
    Require(not S.Step,'Extra typed result');
  finally S.Free end;
end;
procedure CheckMapping(P:TSqlDBPostgresConnectionProperties);
var M:TOrmModel; R:TRestServerDB; O:TOrmLab39Monitor;
begin
  // Properties deve sopravvivere a model e REST server.
  M:=TOrmModel.Create([TOrmLab39Monitor],'root'); R:=nil; O:=nil;
  try
    Require(OrmMapExternal(M,TOrmLab39Monitor,P,'lab39_monitor')<>nil,'External mapping failed');
    R:=TRestServerDB.Create(M,':memory:',False);
    R.Server.CreateMissingTables;
    O:=TOrmLab39Monitor.Create;
    Require(R.Orm.Retrieve(1,O),'External ORM read failed');
    Require((O.ID=1) and (O.Revision=1) and (O.Health=1),'External ORM mapping mismatch');
  finally O.Free; R.Free; M.Free end;
end;
procedure Run(const SocketDir:string);
var P:TSqlDBPostgresConnectionProperties; A,B:TSqlDBConnection;
    I:Integer; H,T0,T1:Int64; Rejected:Boolean;
begin
  // Il runner crea un cluster effimero con socket privato e ruolo sintetico.
  P:=TSqlDBPostgresConnectionProperties.Create(RawUtf8(SocketDir),'postgres','lab39_owner','');
  A:=nil; B:=nil;
  try
    P.ReconnectAfterConnectionError:=False;
    A:=P.NewConnection; A.Connect;
    B:=P.NewConnection; B.Connect;
    Require(Scalar(A,'select pg_backend_pid()',[])<>Scalar(B,'select pg_backend_pid()',[]),'Expected separate connections');
    Require(Scalar(A,'select cast(current_setting(''server_version_num'') as bigint)',[])>=140000,'PostgreSQL >=14 required');
    WriteLn('SERVER_VERSION_NUM ',Scalar(A,'select cast(current_setting(''server_version_num'') as bigint)',[]));
    CheckTypes(A);
    Exec(A,'create table lab39_monitor(id bigint primary key, revision bigint not null check(revision>=0), health integer not null check(health between 0 and 2))',[]);
    Exec(A,'create table lab39_transition(monitor_key bigint not null references lab39_monitor(id), revision bigint not null, health integer not null, primary key(monitor_key,revision))',[]);
    Exec(A,'insert into lab39_monitor values (1,0,0),(2,0,0),(11,0,0),(12,0,0)',[]);
    // Isolation READ COMMITTED: il reader non vede la scrittura prima del commit.
    A.StartTransaction;
    Require(Cas(A,1,0,1),'Initial CAS failed');
    CheckState(B,1,0,0);
    A.Commit;
    CheckState(B,1,1,1);
    // Stale revision: annullare anche il primo CAS valido della stessa UoW.
    B.StartTransaction;
    Require(Cas(B,2,0,2),'First CAS in batch failed');
    Require(not Cas(B,1,0,2),'Stale CAS accepted');
    B.Rollback;
    CheckState(A,2,0,0);
    Require(Scalar(A,'select count(*) from lab39_transition',[])=1,'Rollback left journal');
    // Errore UNIQUE reale: la transazione PostgreSQL deve essere annullata.
    A.StartTransaction;
    Rejected:=False;
    try
      Exec(A,'insert into lab39_monitor values (1,0,0)',[]);
    except on E:ESqlDBException do Rejected:=True end;
    Require(Rejected,'Duplicate accepted');
    A.Rollback;
    CheckState(A,1,1,1);
    // Stessa cardinalita' del workload SQLite Lab38, non identico percorso.
    QueryPerformanceMicroSeconds(T0);
    for I:=1 to 30 do
    begin
      if Odd(I) then H:=1 else H:=2;
      A.StartTransaction;
      Require(Cas(A,11,I-1,H) and Cas(A,12,I-1,H),'Workload CAS failed');
      A.Commit;
    end;
    QueryPerformanceMicroSeconds(T1);
    CheckState(B,11,30,2); CheckState(B,12,30,2);
    Require(Scalar(B,'select count(*) from lab39_transition',[])=61,'Journal count mismatch');
    WriteLn('COMMIT_US ',T1-T0);
    // Connessioni possedute, non ThreadSafeConnection borrowed.
    FreeAndNil(B); FreeAndNil(A);
    CheckMapping(P);
    WriteLn('PASS Lab 39 PostgreSQL');
  finally B.Free; A.Free; P.Free end;
end;
var S:string;
begin
  // Smoke offline: non inizializza libpq e non apre connessioni.
  if (ParamCount=1) and (ParamStr(1)='--offline') then
  begin WriteLn('PASS Lab 39 offline (no database)'); Exit end;
  if (ParamCount<>2) or (ParamStr(1)<>'--fixture') then Halt(2);
  S:=ParamStr(2);
  if (Pos('/tmp/mormot-lab39-',S)<>1) or not DirectoryExists(S) or
     (Pos(':',S)>0) then Halt(2);
  Run(S);
end.
