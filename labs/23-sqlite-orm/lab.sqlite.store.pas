unit lab.sqlite.store;

{$mode delphi}{$H+}

interface

uses
  lab.sqlite.contracts, mormot.rest.sqlite3;

type
  // Un solo proprietario, nessun accesso concorrente. Il server possiede
  // modello e connessione. Il driver raw non aggiorna le cache ORM:
  // le modalita' sono mutuamente esclusive per ogni database nuovo.
  TLabSqliteStore = class
  private
    FServer: TRestServerDB;
    procedure WriteOrm(const Rows: TLabRows; First, Count: Integer;
      BatchMode: Boolean);
    procedure WriteRaw(const Rows: TLabRows; First, Count: Integer;
      Mode: TWriteMode);
  public
    constructor Create(const DbFile: string; Durability: TDurability);
    destructor Destroy; override;
    procedure ReportSettings;
    function WriteRows(const Rows: TLabRows; Mode: TWriteMode;
      Chunk: Integer; InjectRollback: Boolean): TWriteMetrics;
  end;

implementation

uses
  SysUtils, mormot.core.base, mormot.core.os, mormot.db.core,
  mormot.orm.core, mormot.db.raw.sqlite3;

type
  // BINARY standard: il lettore sqlite3 Python non richiede collation private.
  TOrmLab23Row = class(TOrmCaseSensitive)
  private
    FSeqNo, FAmount: Int64;
    FSensor: Integer;
    FLabelText: RawUtf8;
  published
    property SeqNo: Int64 read FSeqNo write FSeqNo;
    property Sensor: Integer read FSensor write FSensor;
    property Amount: Int64 read FAmount write FAmount;
    property LabelText: RawUtf8 read FLabelText write FLabelText;
  end;

const
  InsertPrefix: RawUtf8 = 'INSERT INTO Lab23Row(SeqNo,Sensor,Amount,LabelText) VALUES ';
  InsertOne: RawUtf8 = 'INSERT INTO Lab23Row(SeqNo,Sensor,Amount,LabelText) VALUES (?,?,?,?)';

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    raise Exception.Create(Msg);
end;

function NowUs: Int64;
begin
  QueryPerformanceMicroSeconds(Result);
end;

constructor TLabSqliteStore.Create(const DbFile: string; Durability: TDurability);
const
  Sync: array[TDurability] of TSqlSynchronousMode = (smFull, smNormal, smOff);
begin
  inherited Create;
  // Non riaprire, cancellare o migrare database esistenti.
  Require((DbFile <> '') and (DbFile <> ':memory:') and
    not FileExists(DbFile) and not DirectoryExists(DbFile) and
    not FileExists(DbFile + '-wal') and not FileExists(DbFile + '-shm') and
    not FileExists(DbFile + '-journal'), 'Expected a new lab database');
  FServer := TRestServerDB.CreateWithOwnModel([TOrmLab23Row], DbFile, False);
  try
    FServer.DB.LockingMode := lmNormal;
    FServer.DB.WALMode := True;
    FServer.DB.Synchronous := Sync[Durability];
    FServer.DB.BusyTimeout := 1000;
    FServer.DB.Execute('PRAGMA wal_autocheckpoint=1000');
    Require(FServer.DB.WALMode and (FServer.DB.LockingMode = lmNormal) and
      (FServer.DB.Synchronous = Sync[Durability]), 'SQLite settings mismatch');
    FServer.Server.CreateMissingTables;
    FServer.DB.Execute('CREATE UNIQUE INDEX UX_Lab23_SeqNo ON Lab23Row(SeqNo)');
  except
    FreeAndNil(FServer);
    raise;
  end;
end;

destructor TLabSqliteStore.Destroy;
begin
  FreeAndNil(FServer);
  inherited Destroy;
end;

procedure TLabSqliteStore.ReportSettings;
var
  V: RawUtf8;
  N: Int64;
  Options: TRawUtf8DynArray;
  I: Integer;
begin
  FServer.DB.Execute('SELECT sqlite_version()', V);
  WriteLn('SQLITE_VERSION ', V);
  FServer.DB.Execute('SELECT sqlite_source_id()', V);
  WriteLn('SQLITE_SOURCE_ID ', V);
  FServer.DB.Execute('PRAGMA synchronous', N);
  WriteLn('SYNCHRONOUS ', N);
  FServer.DB.Execute('PRAGMA page_size', N);
  WriteLn('PAGE_SIZE ', N);
  FServer.DB.Execute('PRAGMA cache_size', N);
  WriteLn('CACHE_SIZE ', N);
  FServer.DB.Execute('PRAGMA wal_autocheckpoint', N);
  WriteLn('WAL_AUTOCHECKPOINT ', N);
  FServer.DB.Execute('PRAGMA journal_mode', V);
  WriteLn('JOURNAL_MODE ', V);
  FServer.DB.Execute('PRAGMA locking_mode', V);
  WriteLn('LOCKING_MODE ', V);
  FServer.DB.Execute('PRAGMA compile_options', Options);
  for I := 0 to High(Options) do
    WriteLn('COMPILE_OPTION ', Options[I]);
end;

procedure TLabSqliteStore.WriteOrm(const Rows: TLabRows; First, Count: Integer;
  BatchMode: Boolean);
var
  Row: TOrmLab23Row;
  Batch: TRestBatch;
  IDs: TIDDynArray;
  I, J: Integer;
begin
  Row := TOrmLab23Row.Create;
  Batch := nil;
  try
    // 0: transazione esterna del chiamante, non commit impliciti del batch.
    if BatchMode then
      Batch := TRestBatch.Create(FServer.Orm, TOrmLab23Row, 0,
        [boExtendedJson, boRollbackOnError]);
    for J := 0 to Count - 1 do
    begin
      I := First + J;
      Row.IDValue := 0;
      Row.SeqNo := Rows[I].SeqNo;
      Row.Sensor := Rows[I].Sensor;
      Row.Amount := Rows[I].Amount;
      Row.LabelText := Rows[I].LabelText;
      if BatchMode then
        Require(Batch.Add(Row, True) = J, 'Batch.Add failed')
      else
        Require(FServer.Orm.Add(Row, True) > 0, 'ORM Add failed');
    end;
    if BatchMode then
    begin
      Require(FServer.Orm.BatchSend(Batch, IDs) = 200, 'BatchSend failed');
      Require(Length(IDs) = Count, 'Batch result length mismatch');
      for J := 0 to Count - 1 do
        Require(IDs[J] > 0, 'Batch row failed');
    end;
  finally
    Batch.Free;
    Row.Free;
  end;
end;

procedure BindRow(var Request: TSqlRequest; Param: Integer; const Row: TLabRow);
begin
  // Tutti i parametri sono ribindati, incluso il testo vuoto.
  Request.Bind(Param, Row.SeqNo);
  Request.Bind(Param + 1, Int64(Row.Sensor));
  Request.Bind(Param + 2, Row.Amount);
  Request.Bind(Param + 3, RawUtf8(Row.LabelText));
end;

procedure TLabSqliteStore.WriteRaw(const Rows: TLabRows; First, Count: Integer;
  Mode: TWriteMode);
var
  R: TSqlRequest;
  SQL: RawUtf8;
  I, J, N: Integer;
begin
  // Connessione di proprieta' esclusiva: niente altri thread o operazioni
  // ORM nel blocco. Close obbligatorio anche dopo un errore.
  if Mode = wmRawReuse then
  begin
    try
      R.Prepare(FServer.DB.DB, InsertOne);
      for I := First to First + Count - 1 do
      begin
        BindRow(R, 1, Rows[I]);
        Require(R.Step = SQLITE_DONE, 'raw step failed');
        Require(R.Reset = SQLITE_OK, 'raw reset failed');
      end;
    finally
      R.Close;
    end;
    Exit;
  end;
  I := First;
  while I < First + Count do
  begin
    N := 1;
    if Mode = wmRawMulti then
    begin
      N := First + Count - I;
      if N > 100 then N := 100; // 400 bind, anche sotto il limite storico 999
    end;
    SQL := InsertOne;
    if N > 1 then
    begin
      SQL := InsertPrefix + '(?,?,?,?)';
      for J := 2 to N do SQL := SQL + ',(?,?,?,?)';
    end;
    try
      R.Prepare(FServer.DB.DB, SQL);
      for J := 0 to N - 1 do
        BindRow(R, J * 4 + 1, Rows[I + J]);
      Require(R.Step = SQLITE_DONE, 'raw step failed');
    finally
      R.Close;
    end;
    Inc(I, N);
  end;
end;

function TLabSqliteStore.WriteRows(const Rows: TLabRows; Mode: TWriteMode;
  Chunk: Integer; InjectRollback: Boolean): TWriteMetrics;
var
  I, N: Integer;
  Start, CommitStart, Delta: Int64;
  OrmMode: Boolean;
begin
  Result := Default(TWriteMetrics);
  Require((Length(Rows) > 0) and (Chunk > 0), 'Invalid fixture/chunk');
  Require(not FServer.DB.TransactionActive, 'Unexpected active transaction');
  if Mode = wmOrmAuto then
    Require((Chunk = 1) and not InjectRollback, 'Autocommit requires chunk=1');
  OrmMode := Mode in [wmOrm, wmBatch];
  I := 0;
  Start := NowUs;
  while I < Length(Rows) do
  begin
    N := Length(Rows) - I;
    if N > Chunk then N := Chunk;
    if Mode = wmOrmAuto then
      WriteOrm(Rows, I, N, False)
    else
    begin
      if OrmMode then
        Require(FServer.Orm.TransactionBegin(TOrmLab23Row), 'ORM begin failed')
      else
        FServer.DB.TransactionBegin;
      try
        if OrmMode then
          WriteOrm(Rows, I, N, Mode = wmBatch)
        else
          WriteRaw(Rows, I, N, Mode);
        Require(FServer.DB.TransactionActive, 'Transaction ended before commit');
        if InjectRollback then
          raise Exception.Create('Injected rollback before commit');
        CommitStart := NowUs;
        if OrmMode then FServer.Orm.Commit(1, True)
        else FServer.DB.Commit;
        Delta := NowUs - CommitStart;
        Inc(Result.CommitUs, Delta);
        if Delta > Result.CommitMaxUs then Result.CommitMaxUs := Delta;
        Require(not FServer.DB.TransactionActive, 'Transaction still active');
      except
        if OrmMode then FServer.Orm.RollBack
        else FServer.DB.RollBack;
        raise;
      end;
    end;
    Inc(Result.Chunks);
    Inc(I, N);
  end;
  Result.ElapsedUs := NowUs - Start;
  Result.Rows := I;
  Require(Result.ElapsedUs > 0, 'Timer resolution insufficient');
end;

end.
