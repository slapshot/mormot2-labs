unit lab.bom.sqlite;
{$mode delphi}{$H+}
interface
uses lab.bom.domain,lab.bom.repository,mormot.rest.sqlite3;
type
  // Adapter confinato a un thread; non condividere la connessione.
  TSqliteMonitorStore=class(TInterfacedObject,IMonitorStore)
  private
    FServer:TRestServerDB;
    FInjectRollback:Boolean;
  public
    constructor Create(const Path:string; Seed,InjectRollback:Boolean);
    destructor Destroy;override;
    function Load(ID:Int64):TMonitorSnapshot;
    function Commit(const Changes:TMonitorChanges):TCommitOutcome;
  end;
implementation
uses SysUtils,mormot.core.base,mormot.orm.core,mormot.db.raw.sqlite3;
type
  // Rappresentazioni persistenti mORMot, non business object.
  TOrmLab38Monitor=class(TOrm)
  private
    FRevision:Int64;
    FHealth:Integer;
  published
    property Revision:Int64 read FRevision write FRevision;
    property Health:Integer read FHealth write FHealth;
  end;
  TOrmLab38Transition=class(TOrm)
  private
    FMonitorKey,FRevision:Int64;
    FHealth:Integer;
  published
    property MonitorKey:Int64 read FMonitorKey write FMonitorKey;
    property Revision:Int64 read FRevision write FRevision;
    property Health:Integer read FHealth write FHealth;
  end;
constructor TSqliteMonitorStore.Create(const Path:string; Seed,InjectRollback:Boolean);
var V:RawUtf8; N:Int64;
begin
  inherited Create;
  Require((Path<>'') and (Path<>':memory:'),'Expected fixture file');
  if Seed then
    Require(not FileExists(Path) and not DirectoryExists(Path) and
      not FileExists(Path+'-wal') and not FileExists(Path+'-shm') and
      not FileExists(Path+'-journal'),'Expected new fixture')
  else Require(FileExists(Path),'Missing fixture');
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmLab38Monitor,TOrmLab38Transition],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  FServer.DB.WALMode:=False;
  FServer.DB.Synchronous:=smFull;
  FServer.DB.UseCache:=False;
  FServer.DB.Execute('PRAGMA journal_mode',V);
  FServer.DB.Execute('PRAGMA synchronous',N);
  Require((V='delete') and (N=2) and not FServer.DB.UseCache,'Unexpected DB settings');
  FInjectRollback:=InjectRollback;
  if Seed then
  begin
    FServer.Server.CreateMissingTables;
    FServer.DB.Execute('INSERT INTO Lab38Monitor(ID,Revision,Health) VALUES (1,0,0),(2,0,0),(3,0,0)');
    FServer.DB.Execute('CREATE UNIQUE INDEX UX_Lab38Transition ON Lab38Transition(MonitorKey,Revision)');
  end;
end;
destructor TSqliteMonitorStore.Destroy;
begin FServer.Free; inherited Destroy end;
function TSqliteMonitorStore.Load(ID:Int64):TMonitorSnapshot;
var O:TOrmLab38Monitor;
begin
  O:=TOrmLab38Monitor.Create;
  try
    Require(FServer.Orm.Retrieve(ID,O),'Missing monitor');
    Require((O.Health>=0) and (O.Health<=Ord(High(TMonitorHealth))) and
      (O.Revision>=0),'Invalid stored monitor');
    Result.ID:=O.ID; Result.Revision:=O.Revision; Result.Health:=TMonitorHealth(O.Health);
  finally O.Free end;
end;
function TSqliteMonitorStore.Commit(const Changes:TMonitorChanges):TCommitOutcome;
var I,J:Integer; N:Int64; C:TMonitorSnapshot; Key,Rev,Health:RawUtf8;
begin
  // Solo numeri tipizzati, nessuna stringa da utente in SQL. Il CAS e'
  // specifico SQLite; le due tabelle usano la stessa connessione raw.
  Require(not FServer.DB.TransactionActive,'Unexpected active transaction');
  for I:=0 to High(Changes) do
  begin
    C:=Changes[I];
    Require((C.ID>0) and (C.Revision>=0) and (C.Revision<High(Int64)) and
      (C.Health in [mhAlive,mhOffline]),'Invalid change');
    for J:=0 to I-1 do Require(Changes[J].ID<>C.ID,'Duplicate change');
  end;
  if Length(Changes)=0 then begin Result:=coCommitted; Exit end;
  FServer.DB.TransactionBegin(tbImmediate);
  try
    Require(FServer.DB.TransactionActive,'Begin failed');
    for I:=0 to High(Changes) do
    begin
      C:=Changes[I]; Key:=RawUtf8(IntToStr(C.ID));
      Rev:=RawUtf8(IntToStr(C.Revision)); Health:=RawUtf8(IntToStr(Ord(C.Health)));
      FServer.DB.Execute('UPDATE Lab38Monitor SET Health='+Health+
        ',Revision=Revision+1 WHERE ID='+Key+' AND Revision='+Rev);
      FServer.DB.Execute('SELECT changes()',N);
      if N=0 then
      begin
        FServer.DB.RollBack;
        Require(not FServer.DB.TransactionActive,'Rollback incomplete');
        Result:=coConflict; Exit;
      end;
      Require(N=1,'Unexpected CAS cardinality');
      FServer.DB.Execute('INSERT INTO Lab38Transition(MonitorKey,Revision,Health) VALUES ('+
        Key+','+RawUtf8(IntToStr(C.Revision+1))+','+Health+')');
      if FInjectRollback then
      begin
        FInjectRollback:=False;
        FServer.DB.RollBack;
        Require(not FServer.DB.TransactionActive,'Rollback incomplete');
        Result:=coRolledBack; Exit;
      end;
    end;
    FServer.DB.Commit;
    Require(not FServer.DB.TransactionActive,'Commit incomplete');
    Result:=coCommitted;
  except
    if FServer.DB.TransactionActive then FServer.DB.RollBack;
    raise;
  end;
end;
end.
