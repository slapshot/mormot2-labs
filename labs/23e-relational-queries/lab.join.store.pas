unit lab.join.store;
{$mode delphi}{$H+}
interface
uses lab.join.contracts,mormot.rest.sqlite3;
type
  TJoinStore=class
  private
    FServer:TRestServerDB;
    FCount:Integer;
    function SqlFor(Q:TQuery):UTF8String;
    procedure Fetch(const SQL:UTF8String; Mode:TMode; out R:TProjection);
    procedure NPlusOne(Mode:TMode; out R:TProjection);
    procedure Explain(const Name:string; const SQL:UTF8String);
  public
    constructor Create(const Path:string; N:Integer; Profile:TIndexProfile);
    destructor Destroy; override;
    procedure Report;
    procedure ProbeRelation;
    procedure Plan(Q:TQuery);
    procedure Read(Q:TQuery; Mode:TMode; out R:TProjection);
  end;
implementation
uses SysUtils,mormot.core.base,mormot.orm.base,mormot.orm.core,mormot.db.raw.sqlite3;
type
  TOrmJoinDevice=class(TOrmCaseSensitive)
  private
    FZone:Integer;
  published
    property Zone:Integer read FZone write FZone;
  end;
  // Riferimento per ID, non puntatore a un oggetto posseduto.
  TOrmJoinDeviceID=type TID;
  TOrmJoinObservation=class(TOrmCaseSensitive)
  private
    FDevice:TOrmJoinDeviceID;
    FAmount:Int64;
  published
    property Device:TOrmJoinDeviceID read FDevice write FDevice;
    property Amount:Int64 read FAmount write FAmount;
  end;
const
  ParentsSQL:RawUtf8='SELECT ID,Zone,0 AS N,0 AS Total FROM JoinDevice ORDER BY ID';
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
constructor TJoinStore.Create(const Path:string; N:Integer; Profile:TIndexProfile);
begin
  inherited Create;
  Require((Path<>'') and (Path<>':memory:') and not FileExists(Path) and
    not DirectoryExists(Path) and not FileExists(Path+'-wal') and
    not FileExists(Path+'-shm') and not FileExists(Path+'-journal'),'Expected new DB');
  FCount:=N;
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmJoinDevice,TOrmJoinObservation],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  FServer.DB.WALMode:=True;
  FServer.DB.Synchronous:=smFull;
  FServer.DB.UseCache:=False;
  Require(FServer.DB.WALMode and (FServer.DB.Synchronous=smFull) and
    (FServer.DB.LockingMode=lmNormal) and not FServer.DB.UseCache,'Settings mismatch');
  // TOrm.InitializeTable crea normalmente indici per TID. Qui controlliamo
  // il profilo sperimentale e manteniamo solo gli indici richiesti.
  FServer.Server.CreateMissingTables(0,[itoNoIndex4TID]);
  FServer.DB.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<64) '+
    'INSERT INTO JoinDevice(ID,Zone) SELECT i,(i-1)%4 FROM n');
  FServer.DB.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<'+
    IntToStr(N)+') INSERT INTO JoinObservation(ID,Device,Amount) '+
    'SELECT i,1+(i-1)%60,(i-1)%20001-10000 FROM n');
  if Profile=ipCompound then FServer.DB.Execute('CREATE INDEX IX_Join_DeviceID ON JoinObservation(Device,ID DESC)');
  if Profile=ipCovering then FServer.DB.Execute('CREATE INDEX IX_Join_Cover ON JoinObservation(Device,ID DESC,Amount)');
  FServer.DB.Execute('ANALYZE');
  FServer.DB.Execute('PRAGMA wal_checkpoint(TRUNCATE)');
  FServer.DB.Execute('PRAGMA query_only=ON');
end;
destructor TJoinStore.Destroy;
begin FServer.Free; inherited Destroy end;
procedure TJoinStore.Report;
var V:RawUtf8; N:Int64; A:TRawUtf8DynArray; I:Integer;
begin
  FServer.DB.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FServer.DB.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FServer.DB.Execute('PRAGMA journal_mode',V); WriteLn('JOURNAL_MODE ',V);
  FServer.DB.Execute('PRAGMA synchronous',N); WriteLn('SYNCHRONOUS ',N);
  FServer.DB.Execute('PRAGMA page_size',N); WriteLn('PAGE_SIZE ',N);
  FServer.DB.Execute('PRAGMA cache_size',N); WriteLn('CACHE_SIZE ',N);
  FServer.DB.Execute('PRAGMA automatic_index',N); WriteLn('AUTOMATIC_INDEX ',N);
  FServer.DB.Execute('PRAGMA query_only',N); Require(N=1,'Query only required');
  WriteLn('RESULT_CACHE ',Ord(FServer.DB.UseCache));
  FServer.DB.Execute('PRAGMA compile_options',A);
  for I:=0 to High(A) do WriteLn('COMPILE_OPTION ',A[I]);
end;
procedure TJoinStore.ProbeRelation;
var O:TOrmJoinObservation; D:TOrmJoinDevice;
begin
  O:=TOrmJoinObservation.Create;
  D:=nil;
  try
    D:=TOrmJoinDevice.Create;
    Require(FServer.Orm.Retrieve(1,O),'Observation retrieve failed');
    Require((O.Device=1) and (O.Amount=-10000),'Reference mapping mismatch');
    Require(FServer.Orm.Retrieve(TID(O.Device),D),'Parent retrieve failed');
    Require((D.ID=1) and (D.Zone=0),'Parent mismatch');
    WriteLn('RELATION ',O.ID,' ',O.Device,' ',D.ID,' ',D.Zone);
  finally D.Free; O.Free end;
end;
function TJoinStore.SqlFor(Q:TQuery):UTF8String;
begin
  case Q of
    qDetail:Result:='SELECT o.ID AS ObservationID,d.ID AS DeviceID,d.Zone,o.Amount '+
      'FROM JoinObservation o JOIN JoinDevice d ON d.ID=o.Device WHERE o.ID>'+IntToStr(FCount div 2)+
      ' ORDER BY o.ID LIMIT 256';
    qDashboard:Result:='SELECT d.ID AS DeviceID,d.Zone,count(o.ID) AS N,coalesce(sum(o.Amount),0) AS Total '+
      'FROM JoinDevice d LEFT JOIN JoinObservation o ON o.Device=d.ID GROUP BY d.ID,d.Zone ORDER BY d.ID';
    qZone:Result:='SELECT d.Zone,count(o.ID) AS N,sum(o.Amount) AS Total,count(DISTINCT d.ID) AS Devices '+
      'FROM JoinObservation o JOIN JoinDevice d ON d.ID=o.Device GROUP BY d.Zone HAVING count(o.ID)>0 ORDER BY d.Zone';
    qLatest:Result:='SELECT Device,ObservationID,Amount,Rn FROM (SELECT Device,ID AS ObservationID,Amount,'+
      'row_number() OVER (PARTITION BY Device ORDER BY ID DESC) AS Rn FROM JoinObservation) WHERE Rn<=3 ORDER BY Device,Rn';
    qNPlusOne:Result:=ParentsSQL;
  end;
end;
procedure TJoinStore.Explain(const Name:string;const SQL:UTF8String);
var R:TSqlRequest; V:RawUtf8;
begin
  try
    R.Prepare(FServer.DB.DB,'EXPLAIN QUERY PLAN '+RawUtf8(SQL));
    while R.Step=SQLITE_ROW do
    begin R.FieldUtf8(3,V); WriteLn('PLAN ',Name,' ',V) end;
  finally R.Close end;
end;
procedure TJoinStore.Plan(Q:TQuery);
begin
  Explain(QueryNames[Q],SqlFor(Q));
  if Q=qNPlusOne then
    Explain('nplusone-child','SELECT count(*) AS N,coalesce(sum(Amount),0) AS Total,0 AS X,0 AS Y FROM JoinObservation WHERE Device=1');
end;
procedure TJoinStore.Fetch(const SQL:UTF8String; Mode:TMode; out R:TProjection);
var Req:TSqlRequest; T:TOrmTable; I,J:Integer;
begin
  R.Count:=0; R.Calls:=1;
  if Mode=rmRaw then
  begin
    try
      Req.Prepare(FServer.DB.DB,RawUtf8(SQL));
      while Req.Step=SQLITE_ROW do
      begin
        Require(R.Count<MaxRows,'Projection exceeds cap');
        for J:=0 to 3 do R.Rows[R.Count,J]:=Req.FieldInt(J);
        Inc(R.Count);
      end;
    finally Req.Close end;
  end
  else
  begin
    // SQL esplicito su SQLite nativo, non Where complesso su tabella virtuale.
    T:=FServer.Orm.ExecuteList([TOrmJoinDevice,TOrmJoinObservation],RawUtf8(SQL));
    Require(T<>nil,'ExecuteList failed');
    try
      Require((T.FieldCount=4) and (T.RowCount<=MaxRows),'Unexpected projection shape');
      R.Count:=T.RowCount;
      for I:=1 to T.RowCount do
        for J:=0 to 3 do R.Rows[I-1,J]:=T.GetAsInt64(I,J);
    finally T.Free end;
  end;
end;
procedure TJoinStore.NPlusOne(Mode:TMode;out R:TProjection);
var I:Integer; C:TProjection;
begin
  Fetch(ParentsSQL,Mode,R);
  Require(R.Count=DeviceCount,'Parent count mismatch');
  for I:=0 to R.Count-1 do
  begin
    // Valore numerico proveniente dal DB sintetico, nessun input esterno.
    // 1 SELECT genitori + N SELECT aggregate, non una query per observation.
    Fetch('SELECT count(*) AS N,coalesce(sum(Amount),0) AS Total,0 AS X,0 AS Y FROM JoinObservation WHERE Device='+
      IntToStr(R.Rows[I,0]),Mode,C);
    Require(C.Count=1,'Aggregate shape');
    R.Rows[I,2]:=C.Rows[0,0]; R.Rows[I,3]:=C.Rows[0,1];
    Inc(R.Calls,C.Calls);
  end;
end;
procedure TJoinStore.Read(Q:TQuery;Mode:TMode;out R:TProjection);
begin
  if Q=qNPlusOne then NPlusOne(Mode,R)
  else Fetch(SqlFor(Q),Mode,R);
end;
end.
