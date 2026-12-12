program Lab53eRestMemoryTracking;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, mormot.core.base,
  mormot.orm.base, mormot.orm.core, mormot.db.core, mormot.db.raw.sqlite3, mormot.orm.storage,
  mormot.rest.memserver, mormot.rest.server, mormot.orm.sqlite3, mormot.core.log,
  lab.restmemory.fixture, lab.temp.db, mormot.db.raw.sqlite3.static, mormot.rest.sqlite3;
type
  TTrackingFixture = class
  private
    FTemp: TLabTempDb;
    FModel: TOrmModel;
    FTarget: TRestServerDB;
    FMemory: TMemoryFixture;
  public
    constructor Create;
    destructor Destroy; override;
    property Memory: TMemoryFixture read FMemory;
    property Target: TRestServerDB read FTarget;
  end;
  TTrackingTests = class(TSynTestCase)
  published
    procedure AddUpdateAndNonFinalDelete;
    procedure DirectDirtyTracking;
  end;
  TIssueTests = class(TSynTestCase)
  published
    procedure LastRowDeletion;
  end;
  TEmptyDeletionTests = class(TSynTestCase)
  published
    procedure EmptyAndRepopulate;
    procedure DeleteAllBeforeFlush;
  end;
  TEmptyDeletionSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TRejectDeleteOrm = class(TRestOrmServerDB)
  protected
    function EngineBatchSend(Table: TOrmClass; var Data: RawUtf8;
      var Results: TIDDynArray; ExpectedResultsCount: integer): integer; override;
  public
    Reject: Boolean;
    RejectCalls, RejectedOperations: Integer;
  end;
  TRejectDeleteServer = class(TRestServer)
  public
    constructor Create(aModel: TOrmModel;
      aHandleUserAuthentication: boolean = false); override;
  end;
  TDeleteLoggerTests = class(TSynTestCase)
  published
    procedure RejectedDeleteOnlyBatch;
  end;
  TDeleteLoggerSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TFaultTests = class(TSynTestCase)
  published
    procedure FailedInsertRetry;
  end;
  TFaultSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TBatchDiagnosticTests = class(TSynTestCase)
  private
    procedure Probe(Strict: Boolean);
  published
    procedure DefaultBatch;
    procedure RollbackBatch;
  end;
  TBatchDiagnosticSuite = class(TSynTests)
  published
    procedure Diagnostics;
  end;
  TAddDiagnosticTests = class(TSynTestCase)
  private
    procedure Probe(ForceID: Boolean);
  published
    procedure AutomaticID;
    procedure ExplicitID;
    procedure DuplicateID;
  end;
  TAddDiagnosticSuite = class(TSynTests)
  published
    procedure Diagnostics;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
  TIssueSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
constructor TTrackingFixture.Create;
var V: RawUtf8;
begin
  inherited Create;
  FTemp := TLabTempDb.Create;
  FModel := TOrmModel.Create([TOrmLabMemoryItem]);
  FTarget := TRestServerDB.Create(FModel, FTemp.Path);
  FTarget.Server.CreateMissingTables;
  FTarget.DB.Synchronous := smFull;
  FTarget.DB.Execute('SELECT sqlite_version()', V);
  WriteLn('SQLITE_VERSION ', V);
  FTarget.DB.Execute('SELECT sqlite_source_id()', V);
  WriteLn('SQLITE_SOURCE_ID ', V);
  // TSynTests also writes to the console; do not leave partial provenance
  // lines buffered while its native reporting emits further output.
  Flush(Output);
  FMemory := TMemoryFixture.Create;
  // Upstream documents this offset idiom. Field is outside ORM RTTI.
  FMemory.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, FTarget.Orm);
end;
destructor TTrackingFixture.Destroy;
begin
  // Release source and its IRestOrm reference before destroying destination.
  FMemory.Free;
  FTarget.Free;
  FModel.Free;
  FTemp.Free;
  inherited Destroy;
end;
procedure TTrackingTests.AddUpdateAndNonFinalDelete;
var F: TTrackingFixture; A,B: TID; R: TOrmLabMemoryItem;
begin
  F := TTrackingFixture.Create;
  try
    A := F.Memory.Add('first', 10);
    B := F.Memory.Add('second', 20);
    Check(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 0, 'No implicit persistence');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Initial flush');
    Check(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 2);
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Target.Orm.Retrieve(A, R), 'Target A');
      Check(R.Amount = 10);
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source A');
      R.Amount := 30;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
      RequireMemory(F.Target.Orm.Retrieve(A, R), 'Before flush');
      Check(R.Amount = 10);
      RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Update flush');
      RequireMemory(F.Target.Orm.Retrieve(A, R), 'After flush');
      Check(R.Amount = 30);
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, A), 'Source delete');
      RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Non-final delete flush');
      Check(not F.Target.Orm.Retrieve(A, R), 'A deleted');
      RequireMemory(F.Target.Orm.Retrieve(B, R), 'B survives');
      Check(R.Amount = 20);
      Check(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 1);
      Check(F.Memory.Storage.TrackChangesAndFlush, 'No pending changes');
    finally R.Free end;
  finally F.Free end;
end;
procedure TTrackingTests.DirectDirtyTracking;
const
  AmountFields: array[0..0] of PUtf8Char = ('Amount');
var F: TTrackingFixture; ID: TID; Index: PtrInt; Resident, Copy: TOrmLabMemoryItem;
begin
  F := TTrackingFixture.Create;
  try
    ID := F.Memory.Add('direct', 10);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    F.Memory.Storage.StorageLock(True);
    try
      Index := F.Memory.Storage.IDToIndex(ID);
      RequireMemory(Index >= 0, 'Resident index');
      Resident := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
      Resident.Amount := 123;
      F.Memory.Storage.TrackChangeUpdated(Resident, AmountFields);
    finally F.Memory.Storage.StorageUnlock end;
    Resident := nil;
    Copy := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Target.Orm.Retrieve(ID, Copy), 'Before direct flush');
      Check(Copy.Amount = 10);
      RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Direct flush');
      RequireMemory(F.Target.Orm.Retrieve(ID, Copy), 'After direct flush');
      Check(Copy.Amount = 123);
    finally Copy.Free end;
  finally F.Free end;
end;
procedure TFaultTests.FailedInsertRetry;
var F: TTrackingFixture; ID: TID; R: TOrmLabMemoryItem;
    Ok, Raised: Boolean; N: Int64;
begin
  F := TTrackingFixture.Create;
  try
    // Deterministic destination rejection, not a power-loss simulation.
    F.Target.DB.Execute('CREATE TRIGGER LabReject BEFORE INSERT ON LabMemoryItem ' +
      'BEGIN SELECT RAISE(ABORT, ''lab injected failure''); END');
    ID := F.Memory.Add('retry', 17);
    Ok := False;
    Raised := False;
    try
      Ok := F.Memory.Storage.TrackChangesAndFlush;
    except
      on E: Exception do
      begin
        Raised := True;
        WriteLn('FLUSH_EXCEPTION ', E.ClassName, ': ', E.Message);
      end;
    end;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    WriteLn('ISSUE3_FAILURE returned_success=', Ord(Ok), ' raised=', Ord(Raised),
      ' target_count=', N);
    Check(not Ok, 'Destination rejection must not report success');
    RequireMemory(N = 0, 'Trigger must reject insertion');
    F.Target.DB.Execute('DROP TRIGGER LabReject');
    // No new source mutations: this tests whether pending state survived.
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    WriteLn('ISSUE3_RETRY returned_success=', Ord(Ok), ' target_count=', N);
    Check(Ok, 'Retry succeeds');
    Check(N = 1, 'Retry must preserve pending insertion');
    R := TOrmLabMemoryItem.Create;
    try
      Ok := F.Target.Orm.Retrieve(ID, R);
      Check(Ok, 'Exact retried ID');
      if Ok then Check((R.LabelText = 'retry') and (R.Amount = 17), 'Exact fields');
    finally R.Free end;
  finally F.Free end;
end;
procedure TIssueTests.LastRowDeletion;
var F: TTrackingFixture; A,B: TID; R: TOrmLabMemoryItem; Ok: Boolean;
begin
  F := TTrackingFixture.Create;
  try
    A := F.Memory.Add('first', 10);
    B := F.Memory.Add('last', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 2, 'Seed oracle');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, A), 'Control delete');
      RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Control flush');
      RequireMemory(not F.Target.Orm.Retrieve(A, R), 'Control oracle');
      RequireMemory(F.Target.Orm.Retrieve(B, R), 'Final row exists');
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Final delete');
      Check(F.Memory.Storage.Count = 0);
      Ok := F.Memory.Storage.TrackChangesAndFlush;
      WriteLn('ISSUE3 flush_success=', Ord(Ok), ' source_count=', F.Memory.Storage.Count,
        ' target_count=', F.Target.Orm.TableRowCount(TOrmLabMemoryItem));
      Check(Ok, 'Flush success');
      Check(not F.Target.Orm.Retrieve(B, R), 'Last row must be absent');
      Check(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 0, 'Exact empty target');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Second flush');
      Check(F.Target.Orm.TableRowCount(TOrmLabMemoryItem) = 0, 'No residual row');
    finally R.Free end;
  finally F.Free end;
end;
procedure TEmptyDeletionTests.EmptyAndRepopulate;
var F: TTrackingFixture; ID, NewID: TID; N: Int64; R: TOrmLabMemoryItem;
    Ok: Boolean;
begin
  F := TTrackingFixture.Create;
  try
    Check(F.Memory.Storage.Count = 0, 'Fresh source empty');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Fresh empty flush');
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    Check(N = 0, 'Fresh target empty');
    ID := F.Memory.Add('old', 10);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    RequireMemory(N = 1, 'Seed SQL count');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, ID), 'Delete sole row');
    Check(F.Memory.Storage.Count = 0, 'Source empty after delete');
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    WriteLn('EMPTY_SINGLE flush_success=', Ord(Ok), ' rows=', N);
    Check(Ok, 'Deletion flush success');
    Check(N = 0, 'Sole row absent after flush');
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    Check(Ok, 'Repeated empty flush success');
    Check(N = 0, 'Repeated flush remains empty');
    NewID := F.Memory.Add('new', 30);
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Repopulate flush success');
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    Check(N = 1, 'Exactly one new SQL row');
    R := TOrmLabMemoryItem.Create;
    try
      Ok := F.Target.Orm.Retrieve(NewID, R);
      Check(Ok and (R.LabelText = 'new') and (R.Amount = 30),
        'Exact new identity and payload, including possible ID reuse');
    finally R.Free end;
  finally F.Free end;
end;
procedure TEmptyDeletionTests.DeleteAllBeforeFlush;
var F: TTrackingFixture; A,B,C: TID; N: Int64; Ok: Boolean;
begin
  F := TTrackingFixture.Create;
  try
    A := F.Memory.Add('first', 10);
    B := F.Memory.Add('second', 20);
    C := F.Memory.Add('third', 30);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, A), 'Delete A');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Delete B');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, C), 'Delete C');
    Check(F.Memory.Storage.Count = 0, 'All source rows removed');
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    Check(N = 3, 'All SQL rows still present before flush');
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    WriteLn('EMPTY_MULTI flush_success=', Ord(Ok), ' rows=', N);
    Check(Ok, 'Multi-delete flush success');
    Check(N = 0, 'All SQL rows absent after one flush');
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    Check(Ok, 'Second multi-delete flush success');
    Check(N = 0, 'No residual rows');
  finally F.Free end;
end;
procedure TEmptyDeletionSuite.Reproduction;
begin AddCase(TEmptyDeletionTests) end;
function TRejectDeleteOrm.EngineBatchSend(Table: TOrmClass; var Data: RawUtf8;
  var Results: TIDDynArray; ExpectedResultsCount: integer): integer;
begin
  if not Reject then
    Result := inherited EngineBatchSend(Table, Data, Results, ExpectedResultsCount)
  else
  begin
    Inc(RejectCalls);
    RejectedOperations := ExpectedResultsCount;
    Results := nil;
    Result := 503; // injected send failure BEFORE any SQL execution
  end;
end;
constructor TRejectDeleteServer.Create(aModel: TOrmModel;
  aHandleUserAuthentication: boolean);
begin
  inherited Create(aModel, aHandleUserAuthentication);
  TRejectDeleteOrm.Create(Self, TSqlDataBase.Create(SQLITE_MEMORY_DATABASE_NAME), True);
end;
procedure TDeleteLoggerTests.RejectedDeleteOnlyBatch;
var M: TMemoryFixture; Target: TRejectDeleteServer; Orm: TRejectDeleteOrm;
    ID: TID; N: Int64; V: RawUtf8; Ok, Raised: Boolean;
begin
  M := TMemoryFixture.Create;
  Target := nil;
  try
    Target := TRejectDeleteServer.CreateWithOwnModel([TOrmLabMemoryItem], False);
    Target.LogClass := TSynLog.Void;
    M.Server.LogClass := TSynLog.Void;
    Target.Server.CreateMissingTables;
    Orm := Target.OrmInstance as TRejectDeleteOrm;
    Orm.DB.Execute('SELECT sqlite_version()', V);
    WriteLn('SQLITE_VERSION ', V);
    Orm.DB.Execute('SELECT sqlite_source_id()', V);
    WriteLn('SQLITE_SOURCE_ID ', V);
    Flush(Output);
    M.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, Target.Orm);
    ID := M.Add('delete-logger', 1);
    RequireMemory(M.Storage.TrackChangesAndFlush, 'Seed flush');
    Orm.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    RequireMemory(N = 1, 'Seed SQL count');
    RequireMemory(M.Server.Orm.Delete(TOrmLabMemoryItem, ID), 'Delete sole row');
    Check(M.Storage.Count = 0, 'Source empty');
    Orm.Reject := True;
    Ok := False;
    Raised := False;
    try
      Ok := M.Storage.TrackChangesAndFlush;
    except
      on E: Exception do
      begin
        Raised := True;
        WriteLn('DELETE_LOGGER_EXCEPTION ', E.ClassName, ': ', E.Message);
      end;
    end;
    Orm.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    WriteLn('DELETE_LOGGER success=', Ord(Ok), ' raised=', Ord(Raised),
      ' calls=', Orm.RejectCalls, ' operations=', Orm.RejectedOperations,
      ' target_rows=', N);
    Flush(Output);
    Check(not Raised, 'Failed delete batch must not raise from logging');
    Check(not Ok, 'Injected batch failure must return False');
    Check(Orm.RejectCalls = 1, 'Batch submission actually attempted');
    Check(Orm.RejectedOperations = 1, 'Exactly one operation submitted');
    Check(N = 1, 'Rejected batch leaves original SQL row');
    // Retention and retry are explicitly out of scope (Patch C).
  finally
    M.Free; // releases tracked persistence interface before its owning server
    Target.Free;
  end;
end;
procedure TDeleteLoggerSuite.Reproduction;
begin AddCase(TDeleteLoggerTests) end;
procedure TBatchDiagnosticTests.Probe(Strict: Boolean);
var F: TTrackingFixture; R: TOrmLabMemoryItem; Batch: TRestBatch;
    Results: TIDDynArray; Options: TRestBatchOptions;
    Status, I: Integer; N: Int64; Raised, RowRejected: Boolean;
begin
  F := TTrackingFixture.Create;
  try
    // Destination-only test: no source mutations or TrackChangesAndFlush.
    F.Target.DB.Execute('CREATE TRIGGER LabReject BEFORE INSERT ON LabMemoryItem ' +
      'BEGIN SELECT RAISE(ABORT, ''lab injected failure''); END');
    Options := [boExtendedJson];
    if Strict then Include(Options, boRollbackOnError);
    R := TOrmLabMemoryItem.Create;
    try
      R.IDValue := 42;
      R.LabelText := 'batch-probe';
      R.Amount := 17;
      Batch := TRestBatch.Create(F.Target.Orm, TOrmLabMemoryItem, 10000, Options);
      try
        RequireMemory(Batch.Add(R, True, True, ALL_FIELDS, True) = 0, 'Batch enqueue');
        RequireMemory(Batch.Count = 1, 'Batch count before send');
        Status := -1;
        Raised := False;
        try
          Status := F.Target.Orm.BatchSend(Batch, Results);
        except
          on E: Exception do
          begin
            Raised := True;
            WriteLn('BATCH_EXCEPTION ', E.ClassName, ': ', E.Message);
          end;
        end;
        F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
        WriteLn('BATCH_DIAG strict=', Ord(Strict), ' status=', Status,
          ' raised=', Ord(Raised), ' result_count=', Length(Results), ' rows=', N);
        for I := 0 to High(Results) do
          WriteLn('BATCH_RESULT index=', I, ' value=', Results[I]);
        Check(N = 0, 'Trigger rejected SQL insertion');
        if Strict then
          Check(Raised or (Status <> 200), 'Strict batch must signal failure')
        else
        begin
          RowRejected := Length(Results) = 1;
          if RowRejected then RowRejected := Results[0] <= 0;
          Check(Raised or (Status <> 200) or RowRejected,
            'Default batch must expose rejection by status, exception or per-row result');
        end;
      finally Batch.Free end;
      // Positive control: same payload, fresh batch, trigger removed.
      F.Target.DB.Execute('DROP TRIGGER LabReject');
      Batch := TRestBatch.Create(F.Target.Orm, TOrmLabMemoryItem, 10000, Options);
      try
        R.IDValue := 42;
        RequireMemory(Batch.Add(R, True, True, ALL_FIELDS, True) = 0, 'Control enqueue');
        Results := nil;
        Status := F.Target.Orm.BatchSend(Batch, Results);
        Check(Status = 200, 'Control status');
        Check(Length(Results) = 1, 'Control result count');
        if Length(Results) = 1 then Check(Results[0] = 42, 'Control result ID');
        F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
        Check(N = 1, 'Control SQL count');
        RequireMemory(F.Target.Orm.Retrieve(42, R), 'Control exact ID');
        Check((R.LabelText = 'batch-probe') and (R.Amount = 17), 'Control exact fields');
        WriteLn('BATCH_CONTROL strict=', Ord(Strict), ' status=', Status, ' rows=', N);
      finally Batch.Free end;
    finally R.Free end;
  finally F.Free end;
end;
procedure TBatchDiagnosticTests.DefaultBatch;
begin Probe(False) end;
procedure TBatchDiagnosticTests.RollbackBatch;
begin Probe(True) end;
procedure TBatchDiagnosticSuite.Diagnostics;
begin AddCase(TBatchDiagnosticTests) end;
procedure TAddDiagnosticTests.Probe(ForceID: Boolean);
var F: TTrackingFixture; R: TOrmLabMemoryItem; ID: TID; N: Int64;
    Raised: Boolean;
begin
  F := TTrackingFixture.Create;
  try
    F.Target.DB.Execute('CREATE TRIGGER LabReject BEFORE INSERT ON LabMemoryItem ' +
      'BEGIN SELECT RAISE(ABORT, ''lab injected failure''); END');
    // Raw SQLite control: establish that the fixture really rejects INSERT.
    Raised := False;
    try
      F.Target.DB.Execute('INSERT INTO LabMemoryItem(ID,LabelText,Amount) VALUES(99,''raw'',1)');
    except
      on E: Exception do
      begin
        Raised := True;
        WriteLn('RAW_REJECTION ', E.ClassName, ': ', E.Message);
      end;
    end;
    RequireMemory(Raised, 'Raw SQL must reject insertion');
    F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
    RequireMemory(N = 0, 'Raw control row count');
    R := TOrmLabMemoryItem.Create;
    try
      if ForceID then R.IDValue := 42;
      R.LabelText := 'direct-add';
      R.Amount := 17;
      ID := F.Target.Orm.Add(R, True, ForceID, True);
      F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
      WriteLn('ADD_DIAG force=', Ord(ForceID), ' returned_id=', ID,
        ' object_id=', R.IDValue, ' rows=', N);
      Check(N = 0, 'SQL insert rejected');
      Check(ID = 0, 'Failed ORM Add must return zero');
      F.Target.DB.Execute('DROP TRIGGER LabReject');
      if ForceID then R.IDValue := 42 else R.IDValue := 0;
      ID := F.Target.Orm.Add(R, True, ForceID, True);
      Check(ID > 0, 'Positive control ID');
      if ForceID then Check(ID = 42, 'Explicit ID retained');
      F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
      Check(N = 1, 'Positive control SQL count');
      RequireMemory(F.Target.Orm.Retrieve(ID, R), 'Positive control retrieve');
      Check((R.LabelText = 'direct-add') and (R.Amount = 17), 'Positive control payload');
    finally R.Free end;
  finally F.Free end;
end;
procedure TAddDiagnosticTests.AutomaticID;
begin Probe(False) end;
procedure TAddDiagnosticTests.ExplicitID;
begin Probe(True) end;
procedure TAddDiagnosticTests.DuplicateID;
var F: TTrackingFixture; R: TOrmLabMemoryItem; ID: TID; N: Int64;
begin
  F := TTrackingFixture.Create;
  try
    R := TOrmLabMemoryItem.Create;
    try
      R.IDValue := 42;
      R.LabelText := 'original';
      R.Amount := 10;
      RequireMemory(F.Target.Orm.Add(R, True, True, True) = 42, 'Seed explicit ID');
      R.IDValue := 42;
      R.LabelText := 'duplicate';
      R.Amount := 99;
      ID := F.Target.Orm.Add(R, True, True, True);
      F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem', N);
      WriteLn('ADD_DUPLICATE returned_id=', ID, ' rows=', N);
      Check(ID = 0, 'Duplicate ID must not report successful Add');
      Check(N = 1, 'Exactly one SQL row');
      F.Target.DB.Execute('SELECT count(*) FROM LabMemoryItem WHERE ID=42 AND Amount=10 AND LabelText=''original''', N);
      Check(N = 1, 'Original SQL payload unchanged');
    finally R.Free end;
  finally F.Free end;
end;
procedure TAddDiagnosticSuite.Diagnostics;
begin AddCase(TAddDiagnosticTests) end;
procedure TLabSuite.Storage;
begin AddCase(TTrackingTests) end;
procedure TIssueSuite.Reproduction;
begin AddCase(TIssueTests) end;
procedure TFaultSuite.Reproduction;
begin AddCase(TFaultTests) end;
begin
  if ParamCount = 0 then RunNativeSuite(TLabSuite, 'Lab 53E - tracking control')
  else if (ParamCount = 1) and (ParamStr(1) = 'issue3') then
    RunNativeSuite(TIssueSuite, 'Lab 53E - issue 3 strict reproduction')
  else if (ParamCount = 1) and (ParamStr(1) = 'delete-logger') then
    RunNativeSuite(TDeleteLoggerSuite, 'Lab 53E - rejected delete-only batch')
  else if (ParamCount = 1) and (ParamStr(1) = 'empty-deletion') then
    RunNativeSuite(TEmptyDeletionSuite, 'Lab 53E - empty storage deletion lifecycle')
  else if (ParamCount = 1) and (ParamStr(1) = 'issue3-failure') then
    RunNativeSuite(TFaultSuite, 'Lab 53E - issue 3 failed flush and retry')
  else if (ParamCount = 1) and (ParamStr(1) = 'batch-diagnostic') then
    RunNativeSuite(TBatchDiagnosticSuite, 'Lab 53E - direct batch diagnostics')
  else if (ParamCount = 1) and (ParamStr(1) = 'add-diagnostic') then
    RunNativeSuite(TAddDiagnosticSuite, 'Lab 53E - direct ORM Add diagnostics')
  else ExitCode := 2;
end.
