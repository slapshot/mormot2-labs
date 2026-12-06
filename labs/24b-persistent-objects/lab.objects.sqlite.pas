unit lab.objects.sqlite;
{$mode delphi}{$H+}
interface
uses lab.objects.domain,lab.objects.contracts,mormot.rest.sqlite3;
type
  TMemorySnapshot = procedure(const Tag:string);
  TSqliteItemRepository=class(TInterfacedObject,IItemRepository)
  private
    FServer:TRestServerDB;
    FFailNext:Boolean;
    FReadOnly:Boolean;
    FOnSnapshot:TMemorySnapshot;
  public
    constructor Create(const Path:string;SeedCount:Integer;ReadOnly:Boolean);
    destructor Destroy;override;
    function Load(ID:Integer):TItemData;
    function LoadRange(First,Count:Integer):TItemDataArray;
    procedure SaveChanges(const Changes:TItemDataArray);
    procedure InjectRollback;
    procedure Report;
    procedure ProbeJson(N:Integer;Snapshot:TMemorySnapshot);
    property OnSnapshot:TMemorySnapshot read FOnSnapshot write FOnSnapshot;
  end;
implementation
uses SysUtils,mormot.core.base,mormot.core.os,mormot.orm.core,mormot.db.raw.sqlite3;
type
  TOrmPersistentItem=class(TOrmCaseSensitive)
  private
    FAmount:Int64;
    FPayload:RawUtf8;
  published
    property Amount:Int64 read FAmount write FAmount;
    property Payload:RawUtf8 read FPayload write FPayload;
  end;
function Map(O:TOrmPersistentItem):TItemData;
begin
  Require((O.ID>0) and (O.ID<=High(Integer)),'Invalid row ID');
  Result.ID:=O.ID; Result.Amount:=O.Amount;
  Result.Payload:=RawByteString(O.Payload);
end;
constructor TSqliteItemRepository.Create(const Path:string;SeedCount:Integer;ReadOnly:Boolean);
var V:RawUtf8; N:Int64;
begin
  inherited Create;
  Require((Path<>'') and (Path<>':memory:'),'Expected file');
  if SeedCount>0 then
    Require(not FileExists(Path) and not DirectoryExists(Path) and
      not FileExists(Path+'-wal') and not FileExists(Path+'-shm') and
      not FileExists(Path+'-journal'),'Expected fresh fixture')
  else Require(FileExists(Path),'Missing fixture');
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmPersistentItem],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  FServer.DB.WALMode:=False;
  FServer.DB.Synchronous:=smFull;
  FServer.DB.UseCache:=False;
  FServer.DB.Execute('PRAGMA journal_mode',V);
  Require((V='delete') and (FServer.DB.Synchronous=smFull) and
    not FServer.DB.UseCache,'Unexpected DB settings');
  if SeedCount>0 then
  begin
    FServer.Server.CreateMissingTables;
    FServer.DB.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<'+
      IntToStr(SeedCount)+') INSERT INTO PersistentItem(ID,Amount,Payload) '+
      'SELECT i,i%20001-10000,printf(''%064d'',i) FROM n');
  end;
  FReadOnly:=ReadOnly;
  if ReadOnly then
  begin
    FServer.DB.Execute('PRAGMA query_only=ON');
    FServer.DB.Execute('PRAGMA query_only',N);
    Require(N=1,'query_only failed');
  end;
end;
destructor TSqliteItemRepository.Destroy;
begin
  FServer.Free;
  inherited Destroy;
end;
function TSqliteItemRepository.Load(ID:Integer):TItemData;
var O:TOrmPersistentItem;
begin
  O:=TOrmPersistentItem.Create;
  try
    Require(FServer.Orm.Retrieve(ID,O),'Missing item');
    Result:=Map(O);
  finally O.Free end;
end;
function TSqliteItemRepository.LoadRange(First,Count:Integer):TItemDataArray;
var O:TOrmPersistentItem; I:Integer;
begin
  Require((First>0) and (Count>0) and (First<=High(Integer)-Count+1),'Invalid range');
  Result:=nil;
  SetLength(Result,Count);
  O:=TOrmPersistentItem.Create;
  try
    if Assigned(FOnSnapshot) then FOnSnapshot('PHASE_BEFORE_FILL');
    Require(O.FillPrepare(FServer.Orm,'ID BETWEEN '+IntToStr(First)+' AND '+
      IntToStr(First+Count-1)+' ORDER BY ID','ID,Amount,Payload'),'FillPrepare failed');
    if Assigned(FOnSnapshot) then FOnSnapshot('PHASE_AFTER_FILL_PREPARE');
    I:=0;
    while O.FillOne do
    begin
      Require(I<Count,'Unexpected extra row');
      Result[I]:=Map(O);
      Inc(I);
    end;
    Require(I=Count,'Missing range rows');
    if Assigned(FOnSnapshot) then FOnSnapshot('PHASE_AFTER_FILL_ONE');
  finally O.Free end;
  if Assigned(FOnSnapshot) then FOnSnapshot('PHASE_AFTER_FILL_FREE');
end;
procedure TSqliteItemRepository.SaveChanges(const Changes:TItemDataArray);
var O:TOrmPersistentItem; I:Integer;
begin
  Require(not FReadOnly,'Read-only repository');
  if Length(Changes)=0 then Exit;
  O:=TOrmPersistentItem.Create;
  try
    Require(FServer.Orm.TransactionBegin(TOrmPersistentItem),'Begin failed');
    try
      for I:=0 to High(Changes) do
      begin
        Require(FServer.Orm.Retrieve(Changes[I].ID,O),'Missing updated item');
        O.Amount:=Changes[I].Amount;
        Require(FServer.Orm.Update(O),'Update failed');
        if FFailNext then
        begin FFailNext:=False; raise Exception.Create('Injected pre-commit rollback') end;
      end;
      FServer.Orm.Commit(1,True);
      Require(not FServer.DB.TransactionActive,'Commit incomplete');
    except
      if FServer.DB.TransactionActive then FServer.Orm.RollBack;
      raise;
    end;
  finally O.Free end;
end;
procedure TSqliteItemRepository.InjectRollback;
begin FFailNext:=True end;
procedure TSqliteItemRepository.ProbeJson(N:Integer;Snapshot:TMemorySnapshot);
var SQL,J:RawUtf8; Count:PtrInt; T:TOrmTableJson; I:Integer; Sum:Int64;
    Started,Stopped:Int64;
begin
  Require(FReadOnly and Assigned(Snapshot),'Expected read-only probe');
  SQL:='SELECT ID,Amount,Payload FROM PersistentItem WHERE ID BETWEEN 1 AND '+
    IntToStr(N)+' ORDER BY ID';
  Snapshot('PHASE_BEFORE_JSON');
  Count:=0;
  QueryPerformanceMicroSeconds(Started);
  J:=FServer.DB.ExecuteJson(SQL,False,@Count);
  QueryPerformanceMicroSeconds(Stopped);
  Require((Count=N) and (Length(J)>0),'JSON row count mismatch');
  WriteLn('JSON_ROWS ',Count);
  WriteLn('JSON_BYTES ',Length(J));
  WriteLn('JSON_US ',Stopped-Started);
  Snapshot('PHASE_AFTER_JSON');
  T:=TOrmTableJson.Create(SQL,J);
  try
    Require((T.RowCount=N) and (T.FieldCount=3),'JSON table mismatch');
    Snapshot('PHASE_AFTER_JSON_PARSE');
    Sum:=0;
    for I:=1 to N do
    begin
      Require((T.GetAsInt64(I,0)=I) and
        (T.GetAsInt64(I,1)=ExpectedAmount(I)) and
        (RawByteString(T.GetU(I,2))=ExpectedPayload(I)),'JSON data mismatch');
      Inc(Sum,I);
    end;
    WriteLn('JSON_CHECKSUM ',Sum);
  finally T.Free end;
  J:='';
  Snapshot('PHASE_AFTER_JSON_FREE');
end;
procedure TSqliteItemRepository.Report;
var V:RawUtf8;
begin
  FServer.DB.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FServer.DB.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FServer.DB.Execute('PRAGMA journal_mode',V); WriteLn('JOURNAL_MODE ',V);
  WriteLn('RESULT_CACHE ',Ord(FServer.DB.UseCache));
end;
end.
