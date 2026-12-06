program Lab23CacheConsistency;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, lab.temp.db, mormot.core.base, mormot.db.core, mormot.db.raw.sqlite3,
  mormot.db.raw.sqlite3.static, mormot.orm.base, mormot.orm.core, mormot.rest.sqlite3;
type
  TOrmCacheLabRow = class(TOrmCaseSensitive)
  private
    FAmount: Int64;
  published
    property Amount: Int64 read FAmount write FAmount;
  end;
  // Ownership esclusivo del server; nessuna operazione parallela.
  TCacheExperiment = class
  private
    FServer: TRestServerDB;
    FPath: string;
    function CachedSum: Int64;
    function RawSum: Int64;
    procedure RawInsert;
    procedure Mutate(const Scenario: string);
    procedure Flush;
  public
    constructor Create(const Path, Scenario: string; Enabled: Boolean);
    destructor Destroy; override;
    procedure Run(const Scenario: string; Enabled: Boolean);
  end;
const SumSQL: RawUtf8 = 'SELECT sum(Amount) AS Total FROM CacheLabRow';
procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;
constructor TCacheExperiment.Create(const Path, Scenario: string; Enabled: Boolean);
begin
  inherited Create;
  Require((Path<>'') and (Path<>':memory:') and not FileExists(Path) and
    not DirectoryExists(Path) and not FileExists(Path+'-wal') and
    not FileExists(Path+'-shm') and not FileExists(Path+'-journal'),'Expected new DB');
  FPath:=Path;
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmCacheLabRow],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  // La prova con una seconda connessione usa DELETE, non WAL: il gate
  // WAL-reset del pin 3.51.2 non e' risolto. Nessun checkpoint concorrente.
  FServer.DB.WALMode:=Scenario<>'external';
  FServer.DB.Synchronous:=smFull;
  Require((FServer.DB.WALMode=(Scenario<>'external')) and
    (FServer.DB.Synchronous=smFull) and (FServer.DB.LockingMode=lmNormal),'Settings mismatch');
  FServer.Server.CreateMissingTables;
  FServer.DB.Execute('INSERT INTO CacheLabRow(ID,Amount) VALUES (1,10)');
  FServer.DB.UseCache:=Enabled;
  Require(FServer.DB.UseCache=Enabled,'Cache mismatch');
end;
destructor TCacheExperiment.Destroy;
begin
  FServer.Free;
  inherited Destroy;
end;
function TCacheExperiment.CachedSum: Int64;
var T:TOrmTable;
begin
  T:=FServer.Orm.ExecuteList([TOrmCacheLabRow],SumSQL);
  Require(T<>nil,'ExecuteList failed');
  try
    Require((T.RowCount=1) and (T.FieldCount=1),'Unexpected aggregate');
    Result:=T.GetAsInt64(1,0);
  finally T.Free end;
end;
function TCacheExperiment.RawSum: Int64;
var R:TSqlRequest;
begin
  // Oracolo della connessione corrente: bypass esplicito cache JSON.
  try
    R.Prepare(FServer.DB.DB,SumSQL);
    Require(R.Step=SQLITE_ROW,'Missing aggregate');
    Result:=R.FieldInt(0);
    Require(R.Step=SQLITE_DONE,'Unexpected extra aggregate');
  finally R.Close end;
end;
procedure TCacheExperiment.RawInsert;
var R:TSqlRequest;
begin
  try
    R.Prepare(FServer.DB.DB,'INSERT INTO CacheLabRow(Amount) VALUES (?)');
    R.Bind(1,Int64(20));
    Require(R.Step=SQLITE_DONE,'Raw insert failed');
  finally R.Close end;
end;
procedure TCacheExperiment.Flush;
begin
  // CacheFlush richiede ownership/lock; non equivale a commit o checkpoint.
  FServer.DB.LockAndFlushCache;
  FServer.DB.UnLock;
end;
procedure TCacheExperiment.Mutate(const Scenario: string);
var O:TOrmCacheLabRow; B:TRestBatch; IDs:TIDDynArray; D:TSqlDataBase; V: Int64;
begin
  if Scenario='external' then
  begin
    D:=TSqlDataBase.Create(FPath);
    try
      Require(not D.WALMode,'External probe must use DELETE journal');
      D.Synchronous:=smFull;
      D.Execute('INSERT INTO CacheLabRow(Amount) VALUES (20)');
    finally D.Free end;
    Exit;
  end;
  if Scenario='raw' then begin RawInsert; Exit end;
  if Scenario='execute' then
  begin
    FServer.DB.Execute('INSERT INTO CacheLabRow(Amount) VALUES (20)');
    Exit;
  end;
  if Scenario='rollback' then
  begin
    FServer.DB.TransactionBegin;
    try
      RawInsert;
      Require(RawSum=30,'Transaction visibility mismatch');
      V:=CachedSum;
      WriteLn('IN_TRANSACTION ',V);
      // Non richiedere che la cache sia coerente con raw dentro una tx.
    finally FServer.DB.RollBack end;
    Require(not FServer.DB.TransactionActive,'Rollback failed');
    Exit;
  end;
  if Scenario='commit' then
  begin
    FServer.DB.TransactionBegin;
    try
      RawInsert;
      Require(RawSum=30,'Transaction visibility mismatch');
      FServer.DB.Commit;
    except FServer.DB.RollBack; raise end;
    Require(not FServer.DB.TransactionActive,'Commit failed');
    Exit;
  end;
  O:=TOrmCacheLabRow.Create;
  B:=nil;
  try
    O.Amount:=20;
    if Scenario='orm-add' then Require(FServer.Orm.Add(O,True)>0,'Add failed')
    else if Scenario='orm-update' then
    begin
      O.IDValue:=1;
      Require(FServer.Orm.Update(O),'Update failed');
    end
    else if Scenario='orm-delete' then
    begin
      // Manteniamo SUM non NULL: aggiunta prima del priming avviene in Run.
      Require(FServer.Orm.Delete(TOrmCacheLabRow,1),'Delete failed');
    end
    else if Scenario='batch' then
    begin
      Require(FServer.Orm.TransactionBegin(TOrmCacheLabRow),'Begin failed');
      try
        B:=TRestBatch.Create(FServer.Orm,TOrmCacheLabRow,0,[boExtendedJson,boRollbackOnError]);
        Require(B.Add(O,True)=0,'Batch add failed');
        Require(FServer.Orm.BatchSend(B,IDs)=200,'Batch send failed');
        Require((Length(IDs)=1) and (IDs[0]>0),'Batch result failed');
        FServer.Orm.Commit(1,True);
      except FServer.Orm.RollBack; raise end;
    end
    else raise Exception.Create('Unknown scenario');
  finally B.Free; O.Free end;
end;
procedure TCacheExperiment.Run(const Scenario:string; Enabled:Boolean);
var Before, After, Truth, Fresh, Expected:Int64;
begin
  if Scenario='orm-delete' then
    FServer.DB.Execute('INSERT INTO CacheLabRow(ID,Amount) VALUES (2,20)');
  Before:=CachedSum;
  Require(Before=RawSum,'Initial mismatch');
  Require(CachedSum=Before,'Warm-up mismatch');
  Mutate(Scenario);
  // Nessun Execute wrapper tra mutazione e lettura: non alterare la cache.
  After:=CachedSum;
  Truth:=RawSum;
  Expected:=30;
  if Scenario='rollback' then Expected:=10;
  if (Scenario='orm-update') or (Scenario='orm-delete') then Expected:=20;
  Require(Truth=Expected,'Database truth mismatch');
  Flush;
  Fresh:=CachedSum;
  Require(Fresh=Truth,'Explicit invalidation failed');
  if not Enabled then Require(After=Truth,'Cache off mismatch')
  else if (Scenario<>'raw') and (Scenario<>'external') then
    Require(After=Truth,'Expected automatic invalidation')
  else Require((After=Truth) or (After=Before),'Unexpected cache result');
  WriteLn('RESULT ',Scenario,' ',Ord(Enabled),' ',Before,' ',After,' ',Truth,' ',Fresh);
end;
type
  TCacheTests = class(TSynTestCase)
  published
    procedure CacheScenarios;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TCacheTests.CacheScenarios;
const Scenarios:array[0..8] of string =
 ('orm-add','orm-update','orm-delete','batch','execute','raw','commit','rollback','external');
var Tmp:TLabTempDb; E:TCacheExperiment; I,J:Integer;
begin
  for I:=Low(Scenarios) to High(Scenarios) do
    for J:=0 to 1 do begin
      Tmp:=TLabTempDb.Create;
      try
        E:=TCacheExperiment.Create(Tmp.Path,Scenarios[I],J=1);
        try E.Run(Scenarios[I],J=1) finally E.Free end;
        Check(Tmp.Cleanup,'Scenario completed; temporary storage removed');
      finally Tmp.Free end;
    end;
end;
procedure TLabSuite.Storage;
begin AddCase(TCacheTests) end;

function Run: Integer;
var E:TCacheExperiment; Scenario:string; Enabled:Boolean;
begin
  Result:=2;
  if ParamCount<>3 then Exit;
  Scenario:=ParamStr(2);
  if (ParamStr(3)<>'on') and (ParamStr(3)<>'off') then Exit;
  if (Scenario<>'orm-add') and (Scenario<>'orm-update') and (Scenario<>'orm-delete') and
     (Scenario<>'batch') and (Scenario<>'execute') and (Scenario<>'raw') and
     (Scenario<>'commit') and (Scenario<>'rollback') and (Scenario<>'external') then Exit;
  Enabled:=ParamStr(3)='on';
  try
    E:=TCacheExperiment.Create(ParamStr(1),Scenario,Enabled);
    try E.Run(Scenario,Enabled) finally E.Free end;
    Result:=0;
  except on X:Exception do begin WriteLn(StdErr,'FAIL ',X.ClassName,': ',X.Message); Result:=1 end end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23b2 - storage')
  else ExitCode:=Run;
end.
