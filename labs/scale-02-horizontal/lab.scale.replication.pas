unit lab.scale.replication;

{$mode delphi}{$H+}

interface

uses
  SysUtils, mormot.core.base, mormot.orm.base, mormot.orm.core,
  mormot.rest.sqlite3, lab.temp.db;

type
  TOrmScaleReplicaRow = class(TOrmCaseSensitive)
  private
    FPayload: RawUtf8;
    FRevision: TRecordVersion;
  published
    property Payload: RawUtf8 read FPayload write FPayload;
    property Revision: TRecordVersion read FRevision write FRevision;
  end;

  TReplicaRole = (rrPrimary, rrReplica);

  // Single-threaded laboratory fixture. Owns the server and its private DB.
  // Never exposes the server or its ORM to callers.
  TReplicationNode = class
  private
    FRole: TReplicaRole;
    FTemp: TLabTempDb;
    FServer: TRestServerDB;
    procedure RequirePrimary;
    procedure RequireOpen;
  public
    constructor Create(ARole: TReplicaRole);
    destructor Destroy; override;
    procedure Close;
    procedure Reopen;
    function Add(const Payload: RawUtf8): TID;
    procedure Update(ID: TID; const Payload: RawUtf8);
    procedure Delete(ID: TID);
    function Read(ID: TID; out Payload: RawUtf8;
      out Revision: TRecordVersion): Boolean;
    function Current: TRecordVersion;
    function RowCount: Int64;
    procedure ReportSQLite;
    function SynchronizeFrom(Primary: TReplicationNode;
      ChunkRowLimit: Integer = 0): TRecordVersion;
    // Negative control only: deliberately bypass ORM version tracking.
    procedure FixtureRawUpdate;
  end;

implementation

uses
  mormot.rest.core, mormot.orm.server, mormot.rest.server,
  mormot.db.raw.sqlite3;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    raise EInvalidOp.Create(Msg);
end;

constructor TReplicationNode.Create(ARole: TReplicaRole);
begin
  inherited Create;
  FRole := ARole;
  FTemp := TLabTempDb.Create;
  Reopen;
end;

procedure TReplicationNode.Reopen;
begin
  Require(not Assigned(FServer), 'Node already open');
  try
    FServer := TRestServerDB.CreateWithOwnModel(
    [TOrmScaleReplicaRow, TOrmTableDeleted], FTemp.Path, False);
    FServer.DB.LockingMode := lmNormal;
    FServer.DB.WALMode := True;
    FServer.DB.Synchronous := smFull;
    Require(FServer.DB.WALMode and (FServer.DB.Synchronous = smFull),
      'Unexpected SQLite durability settings');
    FServer.Server.CreateMissingTables;
  except
    FreeAndNil(FServer);
    raise;
  end;
end;

procedure TReplicationNode.Close;
begin
  FreeAndNil(FServer);
end;

procedure TReplicationNode.RequireOpen;
begin
  Require(Assigned(FServer), 'Node is closed');
end;

destructor TReplicationNode.Destroy;
begin
  Close;
  FTemp.Free;
  inherited Destroy;
end;

procedure TReplicationNode.RequirePrimary;
begin
  RequireOpen;
  Require(FRole = rrPrimary, 'Only primary may mutate');
end;

function TReplicationNode.Add(const Payload: RawUtf8): TID;
var
  Row: TOrmScaleReplicaRow;
begin
  RequirePrimary;
  Row := TOrmScaleReplicaRow.Create;
  try
    Row.Payload := Payload;
    Result := FServer.Orm.Add(Row, True);
    Require(Result > 0, 'ORM Add failed');
  finally
    Row.Free;
  end;
end;

procedure TReplicationNode.Update(ID: TID; const Payload: RawUtf8);
var
  Row: TOrmScaleReplicaRow;
begin
  RequirePrimary;
  Row := TOrmScaleReplicaRow.Create;
  try
    Require(FServer.Orm.Retrieve(ID, Row), 'Missing update row');
    Row.Payload := Payload;
    Require(FServer.Orm.Update(Row, 'Payload'), 'ORM Update failed');
  finally
    Row.Free;
  end;
end;

procedure TReplicationNode.Delete(ID: TID);
begin
  RequirePrimary;
  Require(FServer.Orm.Delete(TOrmScaleReplicaRow, ID), 'ORM Delete failed');
end;

function TReplicationNode.Read(ID: TID; out Payload: RawUtf8;
  out Revision: TRecordVersion): Boolean;
var
  Row: TOrmScaleReplicaRow;
begin
  RequireOpen;
  Payload := '';
  Revision := 0;
  Row := TOrmScaleReplicaRow.Create;
  try
    // TRecordVersion is not a simple field. Explicit '*' is required.
    Result := FServer.Orm.Retrieve('ID=?', [], [ID], Row, '*');
    if Result then
    begin
      Payload := Row.Payload;
      Revision := Row.Revision;
    end;
  finally
    Row.Free;
  end;
end;

function TReplicationNode.Current: TRecordVersion;
begin
  RequireOpen;
  Result := FServer.Server.RecordVersionCurrent(TOrmScaleReplicaRow);
end;

function TReplicationNode.RowCount: Int64;
begin
  RequireOpen;
  Result := FServer.Orm.TableRowCount(TOrmScaleReplicaRow);
end;

procedure TReplicationNode.ReportSQLite;
var
  V: RawUtf8;
begin
  RequireOpen;
  FServer.DB.Execute('SELECT sqlite_version()', V);
  WriteLn('SQLITE_VERSION ', V);
  FServer.DB.Execute('SELECT sqlite_source_id()', V);
  WriteLn('SQLITE_SOURCE_ID ', V);
end;

function TReplicationNode.SynchronizeFrom(
  Primary: TReplicationNode; ChunkRowLimit: Integer): TRecordVersion;
begin
  Require((FRole = rrReplica) and Assigned(Primary), 'Invalid replica source');
  Require((Primary <> Self) and (Primary.FRole = rrPrimary),
    'Expected a separate primary');
  RequireOpen;
  Primary.RequireOpen;
  Require(ChunkRowLimit >= 0, 'Invalid chunk limit');
  // Single-threaded native pull. No custom replication algorithm.
  Result := FServer.Server.RecordVersionSynchronizeSlave(
    TOrmScaleReplicaRow, Primary.FServer.Orm, ChunkRowLimit);
  Require(Result >= 0, 'Native synchronization failed');
end;

procedure TReplicationNode.FixtureRawUpdate;
begin
  RequirePrimary;
  FServer.DB.Execute('UPDATE ScaleReplicaRow SET Payload=''raw-bypass''');
end;

end.
