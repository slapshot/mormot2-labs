unit lab.read.store;
{$mode delphi}{$H+}
interface
uses lab.read.contracts, mormot.rest.sqlite3;
type
  // Una sola connessione privata, database sintetico nuovo per ogni processo.
  TReadStore = class
  private
    FServer: TRestServerDB;
    FCount: Integer;
    function ReadRaw(Q: TQueryKind): TReadResult;
    function ReadTable(Q: TQueryKind): TReadResult;
    function ReadObject(Q: TQueryKind): TReadResult;
  public
    constructor Create(const Path, IndexKind: string; Count: Integer; ResultCache: Boolean);
    destructor Destroy; override;
    procedure Report;
    procedure VerifyObjectText;
    procedure Plan(Q: TQueryKind);
    function Read(Q: TQueryKind; M: TReadMode): TReadResult;
  end;
implementation
uses SysUtils, mormot.core.base, mormot.orm.base, mormot.orm.core, mormot.db.raw.sqlite3;
type
  TOrmLab23ReadRow = class(TOrmCaseSensitive)
  private
    FSeqNo,FAmount: Int64;
    FSensor: Integer;
    FLabelText: RawUtf8;
  published
    property SeqNo: Int64 read FSeqNo write FSeqNo;
    property Sensor: Integer read FSensor write FSensor;
    property Amount: Int64 read FAmount write FAmount;
    property LabelText: RawUtf8 read FLabelText write FLabelText;
  end;
procedure Check(B: Boolean; const S: string);
begin
  if not B then raise Exception.Create(S);
end;
constructor TReadStore.Create(const Path, IndexKind: string; Count: Integer; ResultCache: Boolean);
begin
  inherited Create;
  Check((Path<>'') and (Path<>':memory:') and not FileExists(Path) and
    not DirectoryExists(Path) and not FileExists(Path+'-wal') and
    not FileExists(Path+'-shm') and not FileExists(Path+'-journal'), 'Expected new DB');
  Check((IndexKind='base') or (IndexKind='sensor') or (IndexKind='compound') or
    (IndexKind='covering'), 'Invalid index kind');
  FCount := Count;
  FServer := TRestServerDB.CreateWithOwnModel([TOrmLab23ReadRow],Path,False);
  FServer.DB.LockingMode := lmNormal;
  FServer.DB.WALMode := True;
  FServer.DB.Synchronous := smFull;
  Check(FServer.DB.WALMode and (FServer.DB.LockingMode=lmNormal) and
    (FServer.DB.Synchronous=smFull),'Unexpected settings');
  FServer.Server.CreateMissingTables;
  // Fixture SQL set-based, setup escluso dalle letture; ID=SeqNo.
  FServer.DB.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<'+
    IntToStr(Count)+') INSERT INTO Lab23ReadRow(ID,SeqNo,Sensor,Amount,LabelText) '+
    'SELECT i,i,(i-1)%128,(i-1)%20001-10000,CASE (i-1)%4 '+
    'WHEN 0 THEN ''camera'' WHEN 1 THEN ''caff''||char(232) WHEN 2 THEN ''l''''ospite'' ELSE '''' END FROM n');
  FServer.DB.Execute('CREATE UNIQUE INDEX UX_Read_SeqNo ON Lab23ReadRow(SeqNo)');
  if IndexKind='sensor' then FServer.DB.Execute('CREATE INDEX IX_Read_Sensor ON Lab23ReadRow(Sensor)');
  if IndexKind='compound' then FServer.DB.Execute('CREATE INDEX IX_Read_SensorSeq ON Lab23ReadRow(Sensor,SeqNo)');
  if IndexKind='covering' then FServer.DB.Execute('CREATE INDEX IX_Read_Cover ON Lab23ReadRow(Sensor,SeqNo,Amount)');
  FServer.DB.Execute('ANALYZE');
  // Nessuna scrittura successiva. Checkpoint e warm-up non sono temporizzati.
  FServer.DB.Execute('PRAGMA wal_checkpoint(TRUNCATE)');
  FServer.DB.Execute('PRAGMA query_only=ON');
  // Cache dei risultati JSON, distinta dalla page cache SQLite.
  FServer.DB.UseCache := ResultCache;
  Check(FServer.DB.UseCache=ResultCache,'Result cache setting mismatch');
end;
destructor TReadStore.Destroy;
begin
  FServer.Free;
  inherited Destroy;
end;
procedure TReadStore.Report;
var V: RawUtf8; N: Int64; A: TRawUtf8DynArray; I: Integer;
begin
  WriteLn('RESULT_CACHE ',Ord(FServer.DB.UseCache));
  FServer.DB.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FServer.DB.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FServer.DB.Execute('PRAGMA page_size',N); WriteLn('PAGE_SIZE ',N);
  FServer.DB.Execute('PRAGMA cache_size',N); WriteLn('CACHE_SIZE ',N);
  FServer.DB.Execute('PRAGMA query_only',N); Check(N=1,'Not read-only');
  FServer.DB.Execute('PRAGMA compile_options',A);
  for I:=0 to High(A) do WriteLn('COMPILE_OPTION ',A[I]);
end;
procedure TReadStore.VerifyObjectText;
const
  Expected: array[1..4] of RawByteString = ('camera', 'caff'#$C3#$A8, 'l''ospite', '');
var
  O: TOrmLab23ReadRow;
  I,J: Integer;
  Bytes: RawByteString;
begin
  // Diagnostica fuori dal timer. Leggere realmente la proprieta', senza
  // conversioni implicite verso AnsiString o normalizzazione del digest.
  O:=TOrmLab23ReadRow.Create;
  try
    Check(O.FillPrepare(FServer.Orm,'ID BETWEEN 1 AND 4 ORDER BY ID',
      'ID,SeqNo,Sensor,Amount,LabelText'),'UTF8 probe FillPrepare failed');
    I:=0;
    while O.FillOne do
    begin
      Inc(I);
      Check((I<=4) and (O.ID=I),'UTF8 probe row order');
      Bytes:=RawByteString(O.LabelText);
      Write('UTF8_PROBE ',I,' cp=',StringCodePage(Bytes),' hex=');
      for J:=1 to Length(Bytes) do Write(IntToHex(Ord(Bytes[J]),2));
      WriteLn;
      Check(Bytes=Expected[I],'UTF8 object property bytes mismatch');
    end;
    Check(I=4,'UTF8 probe row count');
  finally O.Free end;
end;
procedure TReadStore.Plan(Q: TQueryKind);
var R: TSqlRequest; V: RawUtf8;
begin
  try
    R.Prepare(FServer.DB.DB,'EXPLAIN QUERY PLAN '+SqlFor(Q,FCount));
    while R.Step=SQLITE_ROW do
    begin
      R.FieldUtf8(3,V);
      WriteLn('PLAN ',QueryNames[Q],' ',V);
    end;
  finally R.Close end;
end;
function TReadStore.ReadRaw(Q: TQueryKind): TReadResult;
var R: TSqlRequest; V: RawUtf8; J,K: Integer;
begin
  Result:=Default(TReadResult);
  if Q=qGroup then K:=3 else if Q=qProjection then K:=2 else K:=4;
  try
    R.Prepare(FServer.DB.DB,SqlFor(Q,FCount));
    while R.Step=SQLITE_ROW do
    begin
      Inc(Result.Rows);
      for J:=0 to K-1 do Result.AddInt(R.FieldInt(J));
      if K=4 then begin R.FieldUtf8(4,V); Result.AddText(RawByteString(V)) end;
    end;
  finally R.Close end;
end;
function TReadStore.ReadTable(Q: TQueryKind): TReadResult;
var T: TOrmTable; I,J,K: Integer;
begin
  Result:=Default(TReadResult);
  if Q=qGroup then K:=3 else if Q=qProjection then K:=2 else K:=4;
  T:=FServer.Orm.ExecuteList([TOrmLab23ReadRow],SqlFor(Q,FCount));
  Check(T<>nil,'ExecuteList failed');
  try
    Result.Rows:=T.RowCount;
    Check(T.FieldCount=K+Ord(K=4),'Field count mismatch');
    for I:=1 to T.RowCount do
    begin
      for J:=0 to K-1 do Result.AddInt(T.GetAsInt64(I,J));
      if K=4 then Result.AddText(RawByteString(T.GetU(I,4)));
    end;
  finally T.Free end;
end;
function TReadStore.ReadObject(Q: TQueryKind): TReadResult;
var O: TOrmLab23ReadRow;
begin
  Result:=Default(TReadResult);
  O:=TOrmLab23ReadRow.Create;
  try
    // FillPrepare possiede il TOrmTable interno; FillOne riusa la stessa istanza.
    Check(O.FillPrepare(FServer.Orm,WhereFor(Q,FCount),FieldsFor(Q)),'FillPrepare failed');
    while O.FillOne do
    begin
      Inc(Result.Rows);
      Result.AddInt(O.ID);
      Result.AddInt(O.SeqNo);
      Result.AddInt(O.Sensor);
      Result.AddInt(O.Amount);
      Result.AddText(RawByteString(O.LabelText));
    end;
  finally O.Free end;
end;
function TReadStore.Read(Q: TQueryKind; M: TReadMode): TReadResult;
begin
  Check(Supports(Q,M),'Unsupported combination');
  case M of
    rmRaw: Result:=ReadRaw(Q);
    rmTable: Result:=ReadTable(Q);
    rmObject: Result:=ReadObject(Q);
  end;
end;
end.
