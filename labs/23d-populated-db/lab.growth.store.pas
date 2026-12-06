unit lab.growth.store;
{$mode delphi}{$H+}
interface
uses lab.growth.contracts,mormot.rest.sqlite3;
type
  // Il server possiede modello e unica connessione. Nessun accesso esterno.
  TGrowthStore=class
  private
    FServer:TRestServerDB;
    procedure ApplyOrm(const Rows:TMutations; First,Count:Integer; Op:TOperation; BatchMode:Boolean);
    procedure ApplyRaw(const Rows:TMutations; First,Count:Integer; Op:TOperation);
  public
    constructor Create(const Path:string; SeedCount:Integer; Profile:TIndexProfile);
    destructor Destroy; override;
    procedure Report;
    procedure ReportSize(const Stage:string);
    procedure Checkpoint;
    function Apply(const Rows:TMutations; Chunk:Integer; Op:TOperation; Mode:TMode; Fault:Boolean):TMetrics;
  end;
implementation
uses SysUtils,mormot.core.base,mormot.core.os,mormot.db.core,mormot.db.raw.sqlite3,mormot.orm.core;
type
  TOrmGrowthRow=class(TOrmCaseSensitive)
  private
    FSeqNo,FAmount:Int64;
    FSensor:Integer;
    FLabelText:RawUtf8;
  published
    property SeqNo:Int64 read FSeqNo write FSeqNo;
    property Sensor:Integer read FSensor write FSensor;
    property Amount:Int64 read FAmount write FAmount;
    property LabelText:RawUtf8 read FLabelText write FLabelText;
  end;
const
  SqlFor:array[TOperation] of RawUtf8=(
    'INSERT INTO GrowthRow(SeqNo,Sensor,Amount,LabelText) VALUES (?,?,?,?)',
    'UPDATE GrowthRow SET Amount=? WHERE ID=?',
    'UPDATE GrowthRow SET Sensor=? WHERE ID=?');
procedure Require(B:Boolean;const S:string);
begin
  if not B then raise Exception.Create(S);
end;
function NowUs:Int64;
begin QueryPerformanceMicroSeconds(Result) end;
constructor TGrowthStore.Create(const Path:string; SeedCount:Integer; Profile:TIndexProfile);
begin
  inherited Create;
  Require((Path<>'') and (Path<>':memory:') and not FileExists(Path) and
    not DirectoryExists(Path) and not FileExists(Path+'-wal') and
    not FileExists(Path+'-shm') and not FileExists(Path+'-journal'),'Expected new DB');
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmGrowthRow],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  FServer.DB.WALMode:=True;
  FServer.DB.Synchronous:=smFull;
  FServer.DB.UseCache:=False;
  FServer.DB.Execute('PRAGMA wal_autocheckpoint=1000');
  Require(FServer.DB.WALMode and (FServer.DB.Synchronous=smFull) and
    (FServer.DB.LockingMode=lmNormal) and not FServer.DB.UseCache,'Settings mismatch');
  FServer.Server.CreateMissingTables;
  if SeedCount>0 then
    FServer.DB.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<'+
      IntToStr(SeedCount)+') INSERT INTO GrowthRow(ID,SeqNo,Sensor,Amount,LabelText) '+
      'SELECT i,i,(i-1)%128,(i-1)%20001-10000,CASE (i-1)%4 '+
      'WHEN 0 THEN ''camera'' WHEN 1 THEN ''caff''||char(232) WHEN 2 THEN ''l''''ospite'' ELSE '''' END FROM n');
  // Indici gia' presenti PRIMA della fase misurata, non creati dopo il bulk.
  FServer.DB.Execute('CREATE UNIQUE INDEX UX_Growth_SeqNo ON GrowthRow(SeqNo)');
  if Profile=ipCompound then FServer.DB.Execute('CREATE INDEX IX_Growth_SensorSeq ON GrowthRow(Sensor,SeqNo)');
  if Profile=ipCovering then FServer.DB.Execute('CREATE INDEX IX_Growth_Cover ON GrowthRow(Sensor,SeqNo,Amount)');
  FServer.DB.Execute('ANALYZE');
  Checkpoint;
end;
destructor TGrowthStore.Destroy;
begin FServer.Free; inherited Destroy end;
procedure TGrowthStore.Checkpoint;
var R:TSqlRequest;
begin
  // Checkpoint sincrono sulla stessa connessione, mai concorrente.
  try
    R.Prepare(FServer.DB.DB,'PRAGMA wal_checkpoint(TRUNCATE)');
    Require(R.Step=SQLITE_ROW,'Checkpoint returned no status');
    Require(R.FieldInt(0)=0,'Checkpoint busy');
    Require(R.Step=SQLITE_DONE,'Unexpected checkpoint result');
  finally R.Close end;
end;
procedure TGrowthStore.ReportSize(const Stage:string);
var N:Int64;
begin
  FServer.DB.Execute('PRAGMA page_count',N); WriteLn('PAGES_',Stage,' ',N);
  FServer.DB.Execute('PRAGMA freelist_count',N); WriteLn('FREE_',Stage,' ',N);
end;
procedure TGrowthStore.Report;
var N:Int64; V:RawUtf8; A:TRawUtf8DynArray; I:Integer;
begin
  FServer.DB.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FServer.DB.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FServer.DB.Execute('PRAGMA journal_mode',V); WriteLn('JOURNAL_MODE ',V);
  FServer.DB.Execute('PRAGMA locking_mode',V); WriteLn('LOCKING_MODE ',V);
  FServer.DB.Execute('PRAGMA synchronous',N); WriteLn('SYNCHRONOUS ',N);
  FServer.DB.Execute('PRAGMA page_size',N); WriteLn('PAGE_SIZE ',N);
  FServer.DB.Execute('PRAGMA cache_size',N); WriteLn('CACHE_SIZE ',N);
  FServer.DB.Execute('PRAGMA wal_autocheckpoint',N); WriteLn('WAL_AUTOCHECKPOINT ',N);
  WriteLn('RESULT_CACHE ',Ord(FServer.DB.UseCache));
  FServer.DB.Execute('PRAGMA compile_options',A);
  for I:=0 to High(A) do WriteLn('COMPILE_OPTION ',A[I]);
end;
procedure TGrowthStore.ApplyOrm(const Rows:TMutations; First,Count:Integer; Op:TOperation; BatchMode:Boolean);
var O:TOrmGrowthRow; B:TRestBatch; IDs:TIDDynArray; I,J:Integer; Fields:RawUtf8;
begin
  O:=TOrmGrowthRow.Create;
  B:=nil;
  try
    if BatchMode then B:=TRestBatch.Create(FServer.Orm,TOrmGrowthRow,0,[boExtendedJson,boRollbackOnError]);
    if Op=opAmount then Fields:='Amount' else Fields:='Sensor';
    for J:=0 to Count-1 do
    begin
      I:=First+J;
      if Op=opInsert then
      begin
        O.IDValue:=0;
        O.SeqNo:=Rows[I].SeqNo; O.Sensor:=Rows[I].Sensor; O.Amount:=Rows[I].Amount;
        O.LabelText:=RawUtf8(Rows[I].LabelText);
        if BatchMode then Require(B.Add(O,True)=J,'Batch Add failed')
        else Require(FServer.Orm.Add(O,True)=Rows[I].ID,'Unexpected insert ID');
      end
      else
      begin
        O.IDValue:=Rows[I].ID;
        O.Amount:=Rows[I].Amount; O.Sensor:=Rows[I].Sensor;
        // Aggiornamento parziale: non riscrivere colonne estranee o SeqNo.
        if BatchMode then Require(B.Update(O,Fields)=J,'Batch Update failed')
        else Require(FServer.Orm.Update(O,Fields),'ORM Update failed');
      end;
    end;
    if BatchMode then
    begin
      Require(FServer.Orm.BatchSend(B,IDs)=200,'BatchSend failed');
      Require(Length(IDs)=Count,'Result count mismatch');
      for J:=0 to Count-1 do
        if Op=opInsert then Require(IDs[J]=Rows[First+J].ID,'Batch insert ID mismatch')
        else Require(IDs[J]=200,'Batch update status failed');
    end;
  finally B.Free; O.Free end;
end;
procedure TGrowthStore.ApplyRaw(const Rows:TMutations; First,Count:Integer; Op:TOperation);
var R:TSqlRequest; I:Integer;
begin
  // Uno statement preparato per chunk, rebinding completo. Cache JSON OFF.
  try
    R.Prepare(FServer.DB.DB,SqlFor[Op]);
    for I:=First to First+Count-1 do
    begin
      case Op of
        opInsert:begin
          R.Bind(1,Rows[I].SeqNo); R.Bind(2,Int64(Rows[I].Sensor));
          R.Bind(3,Rows[I].Amount); R.Bind(4,RawUtf8(Rows[I].LabelText));
        end;
        opAmount:begin R.Bind(1,Rows[I].Amount); R.Bind(2,Rows[I].ID) end;
        opSensor:begin R.Bind(1,Int64(Rows[I].Sensor)); R.Bind(2,Rows[I].ID) end;
      end;
      Require(R.Step=SQLITE_DONE,'Raw step failed');
      Require(R.Reset=SQLITE_OK,'Raw reset failed');
    end;
  finally R.Close end;
end;
function TGrowthStore.Apply(const Rows:TMutations; Chunk:Integer; Op:TOperation; Mode:TMode; Fault:Boolean):TMetrics;
var I,N:Integer; Start,CommitStart,Delta:Int64;
begin
  Result:=Default(TMetrics);
  I:=0; Start:=NowUs;
  while I<Length(Rows) do
  begin
    N:=Length(Rows)-I;
    if N>Chunk then N:=Chunk;
    Require(not FServer.DB.TransactionActive,'Unexpected active transaction');
    if Mode=wmRaw then FServer.DB.TransactionBegin
    else Require(FServer.Orm.TransactionBegin(TOrmGrowthRow),'Begin failed');
    try
      if Mode=wmRaw then ApplyRaw(Rows,I,N,Op)
      else ApplyOrm(Rows,I,N,Op,Mode=wmBatch);
      Require(FServer.DB.TransactionActive,'Premature commit');
      if Fault then raise Exception.Create('Injected rollback before commit');
      CommitStart:=NowUs;
      if Mode=wmRaw then FServer.DB.Commit else FServer.Orm.Commit(1,True);
      Delta:=NowUs-CommitStart;
      Require(not FServer.DB.TransactionActive,'Transaction still active');
      Inc(Result.CommitUs,Delta);
      if Delta>Result.MaxCommitUs then Result.MaxCommitUs:=Delta;
    except
      if Mode=wmRaw then FServer.DB.RollBack else FServer.Orm.RollBack;
      Require(not FServer.DB.TransactionActive,'Rollback failed');
      raise;
    end;
    Inc(I,N); Inc(Result.Chunks);
  end;
  Result.Rows:=I; Result.ElapsedUs:=NowUs-Start;
  Require(Result.ElapsedUs>0,'Timer resolution');
end;
end.
