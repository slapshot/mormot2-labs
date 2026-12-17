program Lab53eRestMemoryTracking;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, Classes, SyncObjs, mormot.core.os, mormot.core.test, lab.native.runner, mormot.core.base, mormot.core.text,
  mormot.orm.base, mormot.orm.core, mormot.db.core, mormot.db.raw.sqlite3, mormot.orm.storage,
  mormot.rest.memserver, mormot.rest.server, mormot.orm.sqlite3, mormot.core.log,
  lab.restmemory.fixture, lab.temp.db, mormot.db.raw.sqlite3.static, mormot.rest.sqlite3;
type
  TEngineMaskTests = class(TSynTestCase)
  published
    procedure JsonUpdateAndUnion;
    procedure UntrackedUpdate;
  end;
  TEngineMaskSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TMaskDirectTests = class(TSynTestCase)
  published
    procedure DirectDirtyUnion;
    procedure DirectUpdateOne;
  end;
  TMaskDirectSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TMaskDiagnosticTests = class(TSynTestCase)
  published
    procedure ParseAndIntersect;
    procedure ExplicitBatchEncoding;
    procedure ResidentTracking;
  end;
  TMaskDiagnosticSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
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
  TC3EdgeTests = class(TSynTestCase)
  published
    procedure CleanTailAppendDelete;
  end;
  TC3EdgeSuite = class(TSynTests)
  published
    procedure Reproduction;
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
    Reject, LoseReply: Boolean;
    RejectCalls, RejectedOperations, BatchCalls, LostReplies: Integer;
    LastStatus: Integer;
    LastResults: TIDDynArray;
    // Borrowed test-only barriers, configured before starting a worker,
    // removed only after joining it.
    EnteredSend, ReleaseSend: TEvent;
    BarrierTimedOut: Boolean;
    RejectCapture, RaiseCapture: Boolean;
    {$if defined(LAB_RESTMEMORY_C503) or defined(RESTMEMORY_UPDI_FAULTS)}
    OnCaptureUpdate: TNotifyEvent; // synchronous, borrowed only during a flush
    {$endif}
    CaptureRejectCalls: Integer;
    TraceBatch: Boolean; // only enabled for synthetic diagnostic runs
    SaveWire: Boolean;
    LastWire: RawUtf8; // owned test-only copy before target parsing
    {$ifdef LAB_RESTMEMORY_C1}
    // Borrowed only for synchronous probes; clear before releasing fixture.
    ReenterStorage: TRestStorageInMemory;
    ReenterCapture, ReenterSend, RaiseSend: Boolean;
    ReenterCalls, ReenterFlushAccepted, ReenterResolveAccepted,
      ReenterSnapshotVisible, ReenterConfigRejected: Integer;
    procedure ProbeReentry;
    {$endif}
    function RecordCanBeUpdated(Table: TOrmClass; ID: TID;
      Action: TOrmEvent; ErrorMsg: PRawUtf8 = nil): boolean; override;
  end;
  TRejectDeleteServer = class(TRestServer)
  public
    constructor Create(aModel: TOrmModel;
      aHandleUserAuthentication: boolean = false); override;
  end;
  TRetryFixture = class
  private
    FMemory: TMemoryFixture;
    FTarget: TRejectDeleteServer;
    FOrm: TRejectDeleteOrm; // borrowed from target
  public
    constructor Create;
    destructor Destroy; override;
    function SqlCount(const Predicate: RawUtf8 = ''): Int64;
    property Memory: TMemoryFixture read FMemory;
    property Orm: TRejectDeleteOrm read FOrm;
    property Target: TRejectDeleteServer read FTarget;
  end;
  TRetryMixedTests = class(TSynTestCase)
  published
    procedure RejectedMixedBatch;
  end;
  TRetryMixedSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TPartialBatchTests = class(TSynTestCase)
  private
    procedure Probe(Strict: Boolean; RowsPerTransaction: Cardinal);
  published
    procedure DefaultBatch;
    procedure StrictSingleTransaction;
    procedure StrictChunkedTransaction;
  end;
  TPartialBatchSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TTrackingPartialTests = class(TSynTestCase)
  published
    procedure RealSqlRejection;
  end;
  TTrackingPartialSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TC1BlockedTests = class(TSynTestCase)
  published
    procedure PreSqlRejection;
    procedure PartialRejection;
    procedure LostAcknowledgement;
  end;
  TC1BlockedSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  {$ifdef LAB_RESTMEMORY_C1}
  TC4EdgeTests = class(TSynTestCase)
  private
    procedure PositionProbe(Mode: Integer);
  published
    procedure FirstDirty;
    procedure MiddleDirty;
    procedure LastDirty;
    procedure ConsecutiveDirty;
    procedure SparseDirty;
    procedure DenseDirty;
    procedure MixedOrdering;
    procedure ReentrantCallbacks;
    procedure SendException;
  end;
  TC4EdgeSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TC1FlushWorker = class(TThread)
  private
    FStorage: TRestStorageInMemory;
  protected
    procedure Execute; override;
  public
    FlushOk, Raised: Boolean;
    constructor Create(AStorage: TRestStorageInMemory);
  end;
  TC1ConcurrentTests = class(TSynTestCase)
  private
    procedure Probe(RejectFirst: Boolean);
  published
    procedure SuccessfulSend;
    procedure RejectedSend;
    procedure RepeatedRejectedReplay;
  end;
  TC1ConcurrentSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TC1CaptureTests = class(TSynTestCase)
  private
    procedure Probe(RaiseError: Boolean);
  published
    procedure RejectedEnqueue;
    procedure ExceptionDuringEnqueue;
  end;
  TC1CaptureSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TC1ResolutionTests = class(TSynTestCase)
  published
    procedure VerifiedNonApplication;
    procedure VerifiedApplication;
    procedure ReconciledPartialApplication;
  end;
  TC1ResolutionSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  {$endif}
  TLostReplyTests = class(TSynTestCase)
  published
    procedure AppliedButReplyLost;
  end;
  TLostReplySuite = class(TSynTests)
  published
    procedure Reproduction;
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
{$ifdef LAB_RESTMEMORY_C5}
type
  {$ifndef LAB_RESTMEMORY_C1}
  TUpdiFlushWorker = class(TThread)
  private
    FStorage: TRestStorageInMemory;
  protected
    procedure Execute; override;
  public
    FlushOk, Raised: Boolean;
    constructor Create(AStorage: TRestStorageInMemory);
  end;
  {$endif}
  TC5IndexTests = class(TSynTestCase)
  {$ifdef RESTMEMORY_UPDI_FAULTS}
  private
    FReenterStorage: TRestStorageInMemory;
    FReenterRejected: Boolean;
    procedure ReenterWrite(Sender: TObject);
  {$endif}
  published
    procedure StableIDsAndDenseFallback;
    procedure ConfigurationAndLegacyMasks;
    {$ifdef LAB_RESTMEMORY_C1}
    procedure CaptureFailureKeepsPending;
    {$else}
    procedure BestEffortFailure;
    procedure DirectNotification;
    procedure ConcurrentEpoch;
    {$ifdef RESTMEMORY_UPDI_FAULTS}
    procedure AllocationFallback;
    procedure CaptureReentry;
    {$endif}
    {$endif}
    procedure WireEquivalence;
  end;
  TC5CrossoverTests = class(TSynTestCase)
  published
    procedure DensityBoundary;
  end;
  TC5CrossoverSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
  TC5IndexSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;
{$endif}

procedure MaybeEnableDirtyIndex(Storage: TRestStorageInMemory);
begin
  {$ifdef LAB_RESTMEMORY_C5}
  if GetEnvironmentVariable('RESTMEMORY_DIRTY_INDEX')='1' then
    Storage.TrackChangesUseDirtyIndex(True);
  {$endif}
end;

procedure ReportDirtyIndexState(Storage: TRestStorageInMemory; const Phase: string);
var P: Integer; Scan, Enabled: Boolean;
begin
  P := 0;
  Scan := False;
  Enabled := False;
  {$ifdef LAB_RESTMEMORY_C5}
  Enabled := Storage.TrackChangesDirtyIndexState(P,Scan);
  {$endif}
  WriteLn('C5_STATE phase=',Phase,' enabled=',Ord(Enabled),
    ' pending=',P,' scan=',Ord(Scan));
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
  MaybeEnableDirtyIndex(FMemory.Storage);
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
{$ifdef LAB_RESTMEMORY_C1}
procedure TRejectDeleteOrm.ProbeReentry;
var Data: RawUtf8; Gen: Int64;
begin
  Inc(ReenterCalls);
  if ReenterStorage.TrackChangesAndFlush then
    Inc(ReenterFlushAccepted);
  if ReenterStorage.TrackChangesUnresolved(Data, Gen) then
    Inc(ReenterSnapshotVisible);
  if ReenterStorage.TrackChangesResolve(Gen, True) then
    Inc(ReenterResolveAccepted);
  try
    ReenterStorage.TrackChanges(nil, nil);
  except
    on E: ERestStorage do
      Inc(ReenterConfigRejected);
  end;
end;
{$endif}
function TRejectDeleteOrm.RecordCanBeUpdated(Table: TOrmClass; ID: TID;
  Action: TOrmEvent; ErrorMsg: PRawUtf8): boolean;
begin
  {$ifdef LAB_RESTMEMORY_C1}
  if ReenterCapture and (ReenterStorage <> nil) and (Action = oeUpdate) then
    ProbeReentry;
  {$endif}
  {$if defined(LAB_RESTMEMORY_C503) or defined(RESTMEMORY_UPDI_FAULTS)}
  if (Action = oeUpdate) and Assigned(OnCaptureUpdate) then
    OnCaptureUpdate(Self);
  {$endif}
  if RejectCapture and (Action = oeUpdate) then
  begin
    Inc(CaptureRejectCalls);
    if RaiseCapture then
      raise Exception.Create('lab injected capture exception');
    Result := False;
  end
  else
    Result := inherited RecordCanBeUpdated(Table, ID, Action, ErrorMsg);
end;
function TRejectDeleteOrm.EngineBatchSend(Table: TOrmClass; var Data: RawUtf8;
  var Results: TIDDynArray; ExpectedResultsCount: integer): integer;
begin
  Inc(BatchCalls);
  if SaveWire then
  begin
    LastWire := Data;
    UniqueString(LastWire);
  end;
  LastResults := nil;
  LastStatus := -1;
  {$ifdef LAB_RESTMEMORY_C1}
  if ReenterSend and (ReenterStorage <> nil) then
    ProbeReentry;
  if RaiseSend then
    raise Exception.Create('lab injected send exception before SQL');
  {$endif}
  if EnteredSend <> nil then
  begin
    EnteredSend.SetEvent;
    if ReleaseSend.WaitFor(10000) <> SyncObjs.wrSignaled then
    begin
      BarrierTimedOut := True;
      Results := nil;
      Result := 503;
      LastStatus := Result;
      Exit;
    end;
  end;
  if Reject then
  begin
    Inc(RejectCalls);
    RejectedOperations := ExpectedResultsCount;
    Results := nil;
    Result := 503; // injected send failure BEFORE any SQL execution
  end
  else
  begin
    if TraceBatch then
    begin
      WriteLn('DIAG_BATCH expected=', ExpectedResultsCount, ' bytes=', Length(Data),
        ' prefix=', Copy(Data, 1, 512));
      Flush(Output);
    end;
    try
      Result := inherited EngineBatchSend(Table, Data, Results, ExpectedResultsCount);
    except
      on E: Exception do
      begin
        if TraceBatch then
        begin
          WriteLn('DIAG_BATCH_EXCEPTION ', E.ClassName, ': ', E.Message);
          Flush(Output);
        end;
        raise;
      end;
    end;
    if TraceBatch then
    begin
      WriteLn('DIAG_BATCH_RESULT status=', Result, ' count=', Length(Results));
      Flush(Output);
    end;
    if LoseReply and (Result = 200) then
    begin
      Inc(LostReplies);
      Results := nil;
      Result := 503; // injected lost acknowledgement AFTER successful execution
    end;
  end;
  LastStatus := Result;
  LastResults := Copy(Results);
end;
constructor TRejectDeleteServer.Create(aModel: TOrmModel;
  aHandleUserAuthentication: boolean);
begin
  inherited Create(aModel, aHandleUserAuthentication);
  TRejectDeleteOrm.Create(Self, TSqlDataBase.Create(SQLITE_MEMORY_DATABASE_NAME), True);
end;
constructor TRetryFixture.Create;
var V: RawUtf8;
begin
  inherited Create;
  FMemory := TMemoryFixture.Create;
  FTarget := TRejectDeleteServer.CreateWithOwnModel([TOrmLabMemoryItem], False);
  FTarget.LogClass := TSynLog.Void;
  FMemory.Server.LogClass := TSynLog.Void;
  FTarget.Server.CreateMissingTables;
  FOrm := FTarget.OrmInstance as TRejectDeleteOrm;
  FOrm.DB.Execute('SELECT sqlite_version()', V);
  WriteLn('SQLITE_VERSION ', V);
  FOrm.DB.Execute('SELECT sqlite_source_id()', V);
  WriteLn('SQLITE_SOURCE_ID ', V);
  Flush(Output);
  FMemory.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, FTarget.Orm);
  MaybeEnableDirtyIndex(FMemory.Storage);
end;
destructor TRetryFixture.Destroy;
begin
  FOrm := nil;
  FMemory.Free;
  FTarget.Free;
  inherited Destroy;
end;
function TRetryFixture.SqlCount(const Predicate: RawUtf8): Int64;
var Q: RawUtf8;
begin
  Q := 'SELECT count(*) FROM LabMemoryItem';
  if Predicate <> '' then Q := Q + ' WHERE ' + Predicate;
  FOrm.DB.Execute(Q, Result);
end;
procedure TC3EdgeTests.CleanTailAppendDelete;
var F: TRetryFixture; R: TOrmLabMemoryItem; I, Calls: Integer;
begin
  F := TRetryFixture.Create;
  try
    for I := 1 to 65 do
      RequireMemory(F.Memory.Add('row-'+Int64ToUtf8(I), I)=I, 'Seed IDs');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    Check(F.SqlCount = 65, 'Seed cardinality');
    Check(F.SqlCount('ID BETWEEN 1 AND 65 AND Amount=ID AND LabelText=(''row-'' || ID)') = 65, 'Seed SQL payloads');
    Calls := F.Orm.BatchCalls;
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean flush');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Repeated clean flush');
    Check(F.Orm.BatchCalls = Calls, 'Clean flushes send nothing');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(65, R), 'Retrieve final resident');
      R.Amount := 1000;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Update final resident');
      Check(F.SqlCount('ID=65 AND Amount=65') = 1, 'Tail not persisted early');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Tail flush');
      Check(F.Orm.BatchCalls = Calls+1, 'One tail batch');
      Check(F.SqlCount = 65, 'Tail cardinality');
      Check(F.SqlCount('ID BETWEEN 1 AND 65 AND LabelText=(''row-'' || ID) AND Amount=CASE WHEN ID=65 THEN 1000 ELSE ID END') = 65, 'Exact tail update');
      RequireMemory(F.Memory.Add('row-66', 66)=66, 'Append after clean prefix');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Append flush');
      Check(F.Orm.BatchCalls = Calls+2, 'One append batch');
      Check(F.SqlCount = 66, 'Append cardinality');
      Check(F.SqlCount('ID BETWEEN 1 AND 66 AND LabelText=(''row-'' || ID) AND Amount=CASE WHEN ID=65 THEN 1000 ELSE ID END') = 66, 'Exact append');
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, 1), 'Delete first');
      RequireMemory(F.Memory.Server.Orm.Retrieve(66, R), 'Retrieve last');
      R.Amount := 2000;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Mixed tail update');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Mixed delete and update');
      Check(F.Orm.BatchCalls = Calls+3, 'One mixed batch');
      Check(F.SqlCount = 65, 'Mixed cardinality');
      Check(F.SqlCount('ID BETWEEN 2 AND 66 AND LabelText=(''row-'' || ID) AND Amount=CASE WHEN ID=65 THEN 1000 WHEN ID=66 THEN 2000 ELSE ID END') = 65, 'Exact mixed rows');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean after mixed');
      Check(F.Orm.BatchCalls = Calls+3, 'No residual send');
      Check(not F.Orm.DB.TransactionActive, 'No transaction left open');
    finally R.Free end;
  finally F.Free end;
end;
procedure TC3EdgeSuite.Reproduction;
begin AddCase(TC3EdgeTests) end;
procedure TRetryMixedTests.RejectedMixedBatch;
var F: TRetryFixture; A,B,C: TID; R: TOrmLabMemoryItem;
    OldRows, NewRows: RawUtf8; BeforeCalls: Integer; Ok: Boolean;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('existing', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.SqlCount = 2, 'Seed SQL count');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source retrieve');
      R.Amount := 11;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
    finally R.Free end;
    C := F.Memory.Add('added', 30); // allocate before deletion to avoid ID reuse
    RequireMemory((A <> B) and (A <> C) and (B <> C), 'Distinct identities');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Source delete');
    OldRows := '(ID=' + Int64ToUtf8(A) + ' AND LabelText=''existing'' AND Amount=10)' +
      ' OR (ID=' + Int64ToUtf8(B) + ' AND LabelText=''removed'' AND Amount=20)';
    NewRows := '(ID=' + Int64ToUtf8(A) + ' AND LabelText=''existing'' AND Amount=11)' +
      ' OR (ID=' + Int64ToUtf8(C) + ' AND LabelText=''added'' AND Amount=30)';
    F.Orm.Reject := True;
    BeforeCalls := F.Orm.BatchCalls;
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    Check(not Ok, 'Known pre-SQL failure returns False');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'First send attempted');
    Check(F.Orm.RejectedOperations = 3, 'One add, update and delete');
    Check(F.SqlCount = 2, 'No SQL effect on rejection');
    Check(F.SqlCount(OldRows) = 2, 'Exact original SQL state');
    F.Orm.Reject := False;
    BeforeCalls := F.Orm.BatchCalls;
    // No new source mutations: verify retained work, not new dirty flags.
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    Check(Ok, 'Retry returns success');
    Check(F.Orm.BatchCalls > BeforeCalls, 'Retry must actually submit work');
    Check(F.SqlCount = 2, 'Exact final row count');
    Check(F.SqlCount(NewRows) = 2, 'Exact new SQL identity and payload');
    Check(F.SqlCount('ID=' + Int64ToUtf8(B)) = 0, 'Deleted ID absent');
    WriteLn('RETRY_MIXED success=', Ord(Ok), ' retry_calls=',
      F.Orm.BatchCalls - BeforeCalls, ' target_rows=', F.SqlCount,
      ' old_matching=', F.SqlCount(OldRows), ' new_matching=', F.SqlCount(NewRows));
    Flush(Output);
  finally F.Free end;
end;
procedure TPartialBatchTests.Probe(Strict: Boolean; RowsPerTransaction: Cardinal);
var F: TRetryFixture; A,B: TID; R: TOrmLabMemoryItem; Batch: TRestBatch;
    Options: TRestBatchOptions; Results: TIDDynArray;
    Status,I: Integer; ExpectDeleted, RowsReported: Boolean;
    OldA, OldB, NewA: RawUtf8;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('kept', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.SqlCount = 2, 'Seed SQL count');
    // Reject only the proposed update, not the preceding delete.
    F.Orm.DB.Execute('CREATE TRIGGER LabRejectUpdate BEFORE UPDATE ON LabMemoryItem ' +
      'WHEN NEW.Amount=99 BEGIN SELECT RAISE(ABORT, ''lab reject update''); END');
    OldA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''kept'' AND Amount=10';
    OldB := 'ID=' + Int64ToUtf8(B) + ' AND LabelText=''removed'' AND Amount=20';
    NewA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''kept'' AND Amount=99';
    // Explicit JSON PUT encoding isolates the MainEngineUpdate path.
    // The optimized encoding used by tracking will be a separate probe.
    Options := [boExtendedJson, boNoModelEncoding];
    if Strict then Include(Options, boRollbackOnError);
    ExpectDeleted := (not Strict) or (RowsPerTransaction = 1);
    R := TOrmLabMemoryItem.Create;
    try
      R.IDValue := A;
      R.LabelText := 'kept';
      R.Amount := 99;
      Batch := TRestBatch.Create(F.Target.Orm, TOrmLabMemoryItem,
        RowsPerTransaction, Options);
      try
        Batch.Delete(B);
        Batch.Update(R, ALL_FIELDS, True);
        RequireMemory(Batch.Count = 2, 'Exactly two operations enqueued');
        Results := nil;
        Status := F.Target.Orm.BatchSend(Batch, Results);
        WriteLn('PARTIAL_BATCH strict=', Ord(Strict), ' chunk=', RowsPerTransaction,
          ' status=', Status, ' results=', Length(Results),
          ' rows=', F.SqlCount, ' kept_old=', F.SqlCount(OldA),
          ' deleted_present=', F.SqlCount(OldB));
        for I := 0 to High(Results) do
          WriteLn('PARTIAL_RESULT index=', I, ' value=', Results[I]);
        Flush(Output);
        if Strict then
        begin
          Check(Status <> 200, 'Strict mode reports error');
          Check(Length(Results) = 0, 'No returned row results after exception');
        end
        else
        begin
          Check(Status = 200, 'Default mode reports communication success');
          RowsReported := Length(Results) = 2;
          if RowsReported then
            RowsReported := (Results[0] = 200) and (Results[1] <> 200);
          Check(RowsReported, 'Default exposes successful delete and rejected update');
        end;
        Check(F.SqlCount = 2 - Ord(ExpectDeleted), 'Exact SQL row count');
        Check(F.SqlCount(OldA) = 1, 'Rejected update preserves original payload');
        Check(F.SqlCount(OldB) = 1 - Ord(ExpectDeleted), 'Expected deletion outcome');
        Check(not F.Orm.DB.TransactionActive, 'No transaction left active');
      finally Batch.Free end;
      F.Orm.DB.Execute('DROP TRIGGER LabRejectUpdate');
      RequireMemory(F.Target.Orm.Update(R), 'Positive update control');
      Check(F.SqlCount(NewA) = 1, 'Exact positive-control payload');
    finally R.Free end;
  finally F.Free end;
end;
procedure TPartialBatchTests.DefaultBatch;
begin Probe(False, 10000) end;
procedure TPartialBatchTests.StrictSingleTransaction;
begin Probe(True, 10000) end;
procedure TPartialBatchTests.StrictChunkedTransaction;
begin Probe(True, 1) end;
procedure TPartialBatchSuite.Reproduction;
begin AddCase(TPartialBatchTests) end;
procedure TTrackingPartialTests.RealSqlRejection;
var F: TRetryFixture; A,B: TID; R: TOrmLabMemoryItem;
    OldA, OldB, NewA: RawUtf8; BeforeCalls,I: Integer;
    Ok, RowResults: Boolean;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('kept', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.SqlCount = 2, 'Seed SQL count');
    OldA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''kept'' AND Amount=10';
    OldB := 'ID=' + Int64ToUtf8(B) + ' AND LabelText=''removed'' AND Amount=20';
    NewA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''kept'' AND Amount=99';
    F.Orm.DB.Execute('CREATE TRIGGER LabRejectUpdate BEFORE UPDATE ON LabMemoryItem ' +
      'WHEN NEW.Amount=99 BEGIN SELECT RAISE(ABORT, ''lab reject update''); END');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source retrieve');
      R.Amount := 99;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
    finally R.Free end;
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Source delete');
    BeforeCalls := F.Orm.BatchCalls;
    // The real tracking path chooses its own options and encoding.
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    WriteLn('TRACK_PARTIAL success=', Ord(Ok), ' status=', F.Orm.LastStatus,
      ' results=', Length(F.Orm.LastResults), ' rows=', F.SqlCount,
      ' kept_old=', F.SqlCount(OldA), ' deleted_present=', F.SqlCount(OldB));
    for I := 0 to High(F.Orm.LastResults) do
      WriteLn('TRACK_PARTIAL_RESULT index=', I, ' value=', F.Orm.LastResults[I]);
    Flush(Output);
    Check(not Ok, 'Rejected update must not be reported as flush success');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'One batch submitted');
    Check(F.Orm.LastStatus = 200, 'Characterize current batch transport status');
    RowResults := Length(F.Orm.LastResults) = 2;
    if RowResults then
      RowResults := (F.Orm.LastResults[0] = 200) and (F.Orm.LastResults[1] <> 200);
    Check(RowResults, 'Destination exposes individual operation results');
    Check(F.SqlCount(OldA) = 1, 'Original payload preserved');
    Check(F.SqlCount(OldB) = 0, 'Delete applied');
    Check(F.SqlCount = 1, 'Exact SQL row count after partial batch');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left active');
    F.Orm.DB.Execute('DROP TRIGGER LabRejectUpdate');
    BeforeCalls := F.Orm.BatchCalls;
    // Do not mutate memory again: only retry retained work.
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    WriteLn('TRACK_PARTIAL_RETRY success=', Ord(Ok), ' retry_calls=',
      F.Orm.BatchCalls - BeforeCalls, ' updated=', F.SqlCount(NewA));
    Flush(Output);
    Check(Ok, 'Retry returns success');
    Check(F.Orm.BatchCalls > BeforeCalls, 'Retry submits pending update');
    Check(F.SqlCount(NewA) = 1, 'Exact updated payload persisted');
    Check((F.SqlCount = 1) and (F.SqlCount(OldB) = 0), 'No residual deleted row');
  finally F.Free end;
end;
procedure TTrackingPartialSuite.Reproduction;
begin AddCase(TTrackingPartialTests) end;
procedure TC1BlockedTests.PreSqlRejection;
var F: TRetryFixture; BeforeCalls: Integer;
begin
  F := TRetryFixture.Create;
  try
    F.Memory.Add('first', 10);
    F.Orm.Reject := True;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'First rejection exposed');
    Check(F.SqlCount = 0, 'No SQL effect');
    F.Orm.Reject := False;
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Unresolved remains failure');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No blind replay');
    Check(F.SqlCount = 0, 'No SQL effect while unresolved');
    F.Memory.Add('second', 20);
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'New work cannot bypass unresolved batch');
    Check(F.Orm.BatchCalls = BeforeCalls, 'New work not transmitted');
    Check(F.SqlCount = 0, 'Destination remains empty');
  finally F.Free end;
end;
procedure TC1BlockedTests.PartialRejection;
var F: TRetryFixture; A,B: TID; R: TOrmLabMemoryItem; BeforeCalls: Integer;
    OldA, OldB: RawUtf8; Valid: Boolean;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('kept', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed');
    OldA := 'ID=' + Int64ToUtf8(A) + ' AND Amount=10';
    OldB := 'ID=' + Int64ToUtf8(B);
    F.Orm.DB.Execute('CREATE TRIGGER LabRejectUpdate BEFORE UPDATE ON LabMemoryItem ' +
      'WHEN NEW.Amount=99 BEGIN SELECT RAISE(ABORT, ''lab reject update''); END');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source retrieve');
      R.Amount := 99;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
    finally R.Free end;
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Source delete');
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Partial result must fail');
    Check(F.Orm.LastStatus = 200, 'Transport status');
    Valid := Length(F.Orm.LastResults) = 2;
    if Valid then Valid := (F.Orm.LastResults[0] = 200) and
      (F.Orm.LastResults[1] <> 200);
    Check(Valid, 'Per-operation results');
    Check(F.SqlCount(OldA) = 1, 'Old payload remains');
    Check(F.SqlCount(OldB) = 0, 'Delete applied');
    F.Orm.DB.Execute('DROP TRIGGER LabRejectUpdate');
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Partial unresolved stays false');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No automatic replay of partial batch');
    Check(F.SqlCount(OldA) = 1, 'No silent overwrite');
  finally F.Free end;
end;
procedure TC1BlockedTests.LostAcknowledgement;
var F: TRetryFixture; BeforeCalls: Integer;
begin
  F := TRetryFixture.Create;
  try
    F.Memory.Add('reply-lost', 71);
    F.Orm.LoseReply := True;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Lost reply exposed');
    Check(F.SqlCount('Amount=71') = 1, 'Underlying insert applied');
    F.Orm.LoseReply := False;
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Unknown outcome remains failure');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No blind duplicate insert');
    Check(F.SqlCount = 1, 'One SQL row');
  finally F.Free end;
end;
procedure TC1BlockedSuite.Reproduction;
begin AddCase(TC1BlockedTests) end;

{$ifdef LAB_RESTMEMORY_C1}
procedure TC4EdgeTests.PositionProbe(Mode: Integer);
const N = 65;
var F: TRetryFixture; R: TOrmLabMemoryItem; I, K, Calls: Integer;
    Predicate: RawUtf8;
  function Dirty(ID: Integer): Boolean;
  begin
    case Mode of
      0: Result := ID = 1;
      1: Result := ID = 33;
      2: Result := ID = N;
      3: Result := (ID >= 31) and (ID <= 35);
      4: Result := (ID = 1) or (ID = 33) or (ID = N);
    else Result := True;
    end;
  end;
begin
  F := TRetryFixture.Create;
  try
    for I := 1 to N do
      RequireMemory(F.Memory.Add('row-'+Int64ToUtf8(I), I)=I, 'Seed IDs');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed');
    Check(F.SqlCount = N, 'Seed cardinality');
    Check(F.SqlCount('ID BETWEEN 1 AND 65 AND Amount=ID AND LabelText=(''row-'' || ID)')=N, 'Seed payloads');
    Calls := F.Orm.BatchCalls;
    K := 0;
    Predicate := '';
    R := TOrmLabMemoryItem.Create;
    try
      for I := 1 to N do
        if Dirty(I) then
        begin
          RequireMemory(F.Memory.Server.Orm.Retrieve(I, R), 'Source retrieve');
          R.Amount := 1000 + I;
          RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
          if K <> 0 then Predicate := Predicate + ',';
          Predicate := Predicate + Int64ToUtf8(I);
          Inc(K);
        end;
    finally R.Free end;
    RequireMemory(K > 0, 'Nonempty dirty selection');
    Check(F.SqlCount('Amount=ID')=N, 'No early persistence');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Dirty flush');
    Check(F.Orm.BatchCalls=Calls+1, 'One send');
    Check(Length(F.Orm.LastResults)=K, 'Exact operation count');
    Check(F.SqlCount=N, 'Exact cardinality');
    Check(F.SqlCount('ID BETWEEN 1 AND 65 AND LabelText=(''row-'' || ID) AND Amount=CASE WHEN ID IN ('+Predicate+') THEN ID+1000 ELSE ID END')=N, 'Exact SQL rows');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean followup');
    Check(F.Orm.BatchCalls=Calls+1, 'No residual send');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left open');
  finally F.Free end;
end;

procedure TC4EdgeTests.FirstDirty;
begin PositionProbe(0) end;
procedure TC4EdgeTests.MiddleDirty;
begin PositionProbe(1) end;
procedure TC4EdgeTests.LastDirty;
begin PositionProbe(2) end;
procedure TC4EdgeTests.ConsecutiveDirty;
begin PositionProbe(3) end;
procedure TC4EdgeTests.SparseDirty;
begin PositionProbe(4) end;
procedure TC4EdgeTests.DenseDirty;
begin PositionProbe(5) end;

procedure TC4EdgeTests.MixedOrdering;
var F: TRetryFixture; R: TOrmLabMemoryItem; I, Calls: Integer;
    A,B,C,D: TID; Ordered: Boolean;
begin
  F := TRetryFixture.Create;
  try
    for I := 1 to 65 do
      RequireMemory(F.Memory.Add('row-'+Int64ToUtf8(I), I)=I, 'Seed IDs');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed');
    Calls := F.Orm.BatchCalls;
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, 2), 'Delete 2');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, 4), 'Delete 4');
    A := F.Memory.Add('row-66', 66);
    B := F.Memory.Add('row-67', 67);
    RequireMemory((A=66) and (B=67), 'Appended identities');
    C := 33; D := 65;
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(C,R), 'Middle retrieve');
      R.Amount := 1033;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Middle update');
      RequireMemory(F.Memory.Server.Orm.Retrieve(D,R), 'Tail retrieve');
      R.Amount := 1065;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Tail update');
    finally R.Free end;
    Check(F.SqlCount('Amount=ID')=65, 'No early persistence');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Mixed flush');
    Check(F.Orm.BatchCalls=Calls+1, 'One mixed send');
    Ordered := Length(F.Orm.LastResults)=6;
    if Ordered then
      Ordered := (F.Orm.LastResults[0]=200) and (F.Orm.LastResults[1]=200) and
        (F.Orm.LastResults[2]=A) and (F.Orm.LastResults[3]=B) and
        (F.Orm.LastResults[4]=200) and (F.Orm.LastResults[5]=200);
    Check(Ordered, 'Delete, add, update outcomes in order');
    Check(F.SqlCount=65, 'Exact cardinality');
    Check(F.SqlCount('ID BETWEEN 1 AND 67 AND ID NOT IN (2,4) AND LabelText=(''row-'' || ID) AND Amount=CASE WHEN ID IN (33,65) THEN ID+1000 ELSE ID END')=65, 'Exact mixed SQL rows');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean followup');
    Check(F.Orm.BatchCalls=Calls+1, 'No residual send');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left open');
  finally F.Free end;
end;

procedure TC4EdgeTests.ReentrantCallbacks;
var F: TRetryFixture; R: TOrmLabMemoryItem; ID: TID; Calls: Integer;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('row', 1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R), 'Retrieve');
      R.Amount := 2;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Update');
    finally R.Free end;
    Calls := F.Orm.BatchCalls;
    F.Orm.ReenterStorage := F.Memory.Storage;
    F.Orm.ReenterCapture := True;
    F.Orm.ReenterSend := True;
    try
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Outer flush succeeds');
      Check(F.Orm.ReenterCalls>=2, 'Capture and send callbacks reached');
      Check(F.Orm.ReenterFlushAccepted=0, 'No reentrant flush accepted');
      Check(F.Orm.ReenterSnapshotVisible=0, 'No in-flight snapshot exposed');
      Check(F.Orm.ReenterResolveAccepted=0, 'No in-flight resolution');
      Check(F.Orm.ReenterConfigRejected=F.Orm.ReenterCalls, 'Reconfiguration rejected during flush');
    finally
      F.Orm.ReenterCapture := False;
      F.Orm.ReenterSend := False;
      F.Orm.ReenterStorage := nil;
    end;
    Check(F.Orm.BatchCalls=Calls+1, 'One outer send');
    Check(F.SqlCount('Amount=2 AND LabelText=''row''')=1, 'Exact SQL payload');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean followup');
    Check(F.Orm.BatchCalls=Calls+1, 'No residual send');
    F.Memory.Storage.TrackChanges(nil,nil);
    F.Memory.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields,F.Target.Orm);
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Reconfigure after completion');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left open');
  finally F.Free end;
end;

procedure TC4EdgeTests.SendException;
var F: TRetryFixture; Data, Saved: RawUtf8; Gen, Gen2: Int64;
    Calls: Integer; Rejected: Boolean;
begin
  F := TRetryFixture.Create;
  try
    RequireMemory(F.Memory.Add('exception-row', 71)>0, 'Add');
    Calls := F.Orm.BatchCalls;
    F.Orm.RaiseSend := True;
    try
      Check(not F.Memory.Storage.TrackChangesAndFlush, 'Exception reported as failure');
    finally F.Orm.RaiseSend := False end;
    Check(F.Orm.BatchCalls=Calls+1, 'One attempted send');
    Check(F.SqlCount=0, 'No SQL effect');
    Check(F.Memory.Storage.TrackChangesUnresolved(Saved,Gen), 'Snapshot retained');
    Check((Saved<>'') and (Gen>0), 'Payload and token retained');
    Rejected := False;
    try
      F.Memory.Storage.TrackChanges(nil,nil);
    except
      on E: ERestStorage do Rejected := True;
    end;
    Check(Rejected, 'Cannot reconfigure unresolved storage');
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'No blind retry');
    Check(F.Orm.BatchCalls=Calls+1, 'No second send');
    Check(F.Memory.Storage.TrackChangesUnresolved(Data,Gen2), 'Snapshot still available');
    Check((Data=Saved) and (Gen=Gen2), 'Original payload and token');
    Check(F.Memory.Storage.TrackChangesResolve(Gen,False), 'Authorize verified nonapplication');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Authorized replay');
    Check(F.Orm.BatchCalls=Calls+2, 'One explicit replay');
    Check(F.SqlCount('Amount=71 AND LabelText=''exception-row''')=1, 'Exact SQL payload');
    Check(F.SqlCount=1, 'Exact cardinality');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data,Gen2), 'Snapshot released');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Clean followup');
    Check(F.Orm.BatchCalls=Calls+2, 'No residual send');
    F.Memory.Storage.TrackChanges(nil,nil);
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Tracking disabled after completion');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left open');
  finally F.Free end;
end;

procedure TC4EdgeSuite.Reproduction;
begin AddCase(TC4EdgeTests) end;

constructor TC1FlushWorker.Create(AStorage: TRestStorageInMemory);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FStorage := AStorage;
end;
procedure TC1FlushWorker.Execute;
begin
  try
    FlushOk := FStorage.TrackChangesAndFlush;
  except
    on E: Exception do Raised := True;
  end;
end;
procedure TC1ConcurrentTests.Probe(RejectFirst: Boolean);
var F: TRetryFixture; Worker: TC1FlushWorker; Entered, Release: TEvent;
    A,B,C: TID; Data, QA,QB,QC: RawUtf8;
    Gen: Int64; BeforeCalls: Integer; Joined: Boolean;
  procedure SetAmount(Value: Integer);
  var Rec: TOrmLabMemoryItem;
  begin
    Rec := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, Rec), 'Source retrieve A');
      Rec.Amount := Value;
      RequireMemory(F.Memory.Server.Orm.Update(Rec), 'Source update A');
    finally Rec.Free end;
  end;
begin
  F := TRetryFixture.Create;
  Entered := nil;
  Release := nil;
  Worker := nil;
  Joined := False;
  try
    A := F.Memory.Add('existing', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.SqlCount = 2, 'Seed SQL count');
    QA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''existing'' AND Amount=';
    QB := 'ID=' + Int64ToUtf8(B);
    SetAmount(11);
    Entered := TEvent.Create(nil, True, False, '');
    Release := TEvent.Create(nil, True, False, '');
    F.Orm.EnteredSend := Entered;
    F.Orm.ReleaseSend := Release;
    F.Orm.Reject := RejectFirst;
    BeforeCalls := F.Orm.BatchCalls;
    Worker := TC1FlushWorker.Create(F.Memory.Storage);
    Worker.Start;
    try
      RequireMemory(Entered.WaitFor(10000) = SyncObjs.wrSignaled,
        'Worker reached actual destination send');
      // At this barrier the immutable snapshot is captured, SQL not executed.
      Check(not F.Memory.Storage.TrackChangesAndFlush, 'Overlapping flush rejected');
      Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen),
        'In-flight snapshot is not available for resolution');
      SetAmount(12);
      C := F.Memory.Add('added-during-send', 30);
      RequireMemory((C <> A) and (C <> B), 'Distinct identities');
      QC := 'ID=' + Int64ToUtf8(C) + ' AND LabelText=''added-during-send'' AND Amount=30';
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Concurrent delete B');
      Check(F.Memory.Storage.Count = 2, 'Source remains usable during destination send');
    finally
      Release.SetEvent;
      Worker.WaitFor;
      Joined := True;
      F.Orm.EnteredSend := nil;
      F.Orm.ReleaseSend := nil;
    end;
    Check(not F.Orm.BarrierTimedOut, 'Mutation completed before barrier timeout');
    Check(not Worker.Raised, 'Worker did not raise');
    Check(Worker.FlushOk = (not RejectFirst), 'Worker result');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'Only one initial submission');
    Check(F.SqlCount(QA + Int64ToUtf8(11 - Ord(RejectFirst))) = 1,
      'Only captured value applied or old value retained');
    Check(F.SqlCount(QB) = 1, 'Concurrent deletion not sent yet');
    Check(F.SqlCount(QC) = 0, 'Concurrent addition not sent yet');
    if RejectFirst then
    begin
      RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'Retained batch');
      Check(Gen > 0, 'Unresolved attempt token');
      BeforeCalls := F.Orm.BatchCalls;
      Check(not F.Memory.Storage.TrackChangesAndFlush, 'New changes blocked');
      Check(F.Orm.BatchCalls = BeforeCalls, 'No blind replay');
      F.Orm.Reject := False;
      Check(F.Memory.Storage.TrackChangesResolve(Gen, False), 'Verified non-application');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Authorized replay');
      Check(F.SqlCount(QA + '11') = 1, 'Retained snapshot value');
      Check((F.SqlCount(QB) = 1) and (F.SqlCount(QC) = 0),
        'New add and delete not mixed into replay');
    end;
    BeforeCalls := F.Orm.BatchCalls;
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Flush concurrent mutations');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'Exactly one later submission');
    Check(F.SqlCount(QA + '12') = 1, 'Newer value persisted');
    Check(F.SqlCount(QB) = 0, 'Concurrent delete persisted');
    Check(F.SqlCount(QC) = 1, 'Concurrent add persisted');
    Check(F.SqlCount = 2, 'Exact final SQL cardinality');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'No unresolved batch');
    WriteLn('C1_CONCURRENT rejected=', Ord(RejectFirst), ' target_rows=', F.SqlCount);
    Flush(Output);
  finally
    // Release before destruction on every exit path.
    if Release <> nil then Release.SetEvent;
    if Worker <> nil then
    begin
      if not Joined then Worker.WaitFor;
      Worker.Free;
    end;
    F.Orm.EnteredSend := nil;
    F.Orm.ReleaseSend := nil;
    Release.Free;
    Entered.Free;
    F.Free;
  end;
end;
procedure TC1ConcurrentTests.SuccessfulSend;
begin Probe(False) end;
procedure TC1ConcurrentTests.RejectedSend;
begin Probe(True) end;
procedure TC1ConcurrentTests.RepeatedRejectedReplay;
var F: TRetryFixture; G1,G2,G3: Int64; Data, Original: RawUtf8;
    BeforeCalls: Integer; ID: TID;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('repeated', 42);
    F.Orm.Reject := True;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'First rejection');
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Original, G1), 'First snapshot');
    Check(F.SqlCount = 0, 'Verified not applied');
    Check(F.Memory.Storage.TrackChangesResolve(G1, False), 'Authorize once');
    Check(not F.Memory.Storage.TrackChangesResolve(G1, False), 'No second authorization');
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Second rejection');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'Exactly one replay');
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, G2), 'Second snapshot');
    Check((G2 > G1) and (Data = Original), 'New token, unchanged payload');
    Check(not F.Memory.Storage.TrackChangesResolve(G1, True), 'Stale token rejected');
    Check(F.SqlCount = 0, 'Still not applied');
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'No automatic third send');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No bypass');
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, G3), 'Still retained');
    Check((G3 = G2) and (Data = Original), 'No state change without authorization');
    F.Orm.Reject := False;
    Check(F.Memory.Storage.TrackChangesResolve(G2, False), 'Authorize verified retry');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Third send succeeds');
    Check(F.SqlCount('ID=' + Int64ToUtf8(ID) + ' AND LabelText=''repeated'' AND Amount=42') = 1,
      'Exact retried payload');
    Check(F.SqlCount = 1, 'Exactly one row');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, G3), 'Snapshot released');
  finally F.Free end;
end;
procedure TC1ConcurrentSuite.Reproduction;
begin AddCase(TC1ConcurrentTests) end;

procedure TC1CaptureTests.Probe(RaiseError: Boolean);
var F: TRetryFixture; A,B,C: TID; R: TOrmLabMemoryItem;
    QA,QB,QC,Data: RawUtf8; Gen: Int64; BeforeCalls: Integer;
    Ok, Raised: Boolean;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('existing', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    RequireMemory(F.SqlCount = 2, 'Seed SQL count');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source retrieve');
      R.Amount := 11;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
    finally R.Free end;
    C := F.Memory.Add('added', 30);
    RequireMemory((A <> B) and (A <> C) and (B <> C), 'Distinct IDs');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Source delete');
    QA := 'ID=' + Int64ToUtf8(A) + ' AND LabelText=''existing'' AND Amount=';
    QB := 'ID=' + Int64ToUtf8(B) + ' AND LabelText=''removed'' AND Amount=20';
    QC := 'ID=' + Int64ToUtf8(C) + ' AND LabelText=''added'' AND Amount=30';
    // Capture visits deletes, adds, then updates. Fail at the last phase.
    F.Orm.RaiseCapture := RaiseError;
    F.Orm.RejectCapture := True;
    BeforeCalls := F.Orm.BatchCalls;
    Raised := False;
    Ok := False;
    try
      Ok := F.Memory.Storage.TrackChangesAndFlush;
    except
      on E: Exception do Raised := True;
    end;
    Check(not Raised, 'Capture failure must not escape');
    Check(not Ok, 'Capture failure returns False');
    Check(F.Orm.CaptureRejectCalls = 1, 'Injected update authorization reached');
    Check(F.Orm.BatchCalls = BeforeCalls, 'Nothing submitted');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen),
      'No incomplete serialized batch published');
    Check(F.SqlCount(QA + '10') = 1, 'Original A');
    Check(F.SqlCount(QB) = 1, 'Original B');
    Check(F.SqlCount(QC) = 0, 'No C');
    Check(F.SqlCount = 2, 'Exact original cardinality');
    F.Orm.RejectCapture := False;
    // No new source mutations or explicit resolution: capture never sent.
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Complete recapture succeeds');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'Exactly one later submission');
    Check(Length(F.Orm.LastResults) = 3, 'All three operations retained');
    Check(F.SqlCount(QA + '11') = 1, 'Retained update persisted');
    Check(F.SqlCount('ID=' + Int64ToUtf8(B)) = 0, 'Retained delete persisted');
    Check(F.SqlCount(QC) = 1, 'Retained add persisted');
    Check(F.SqlCount = 2, 'Exact final cardinality');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'No unresolved batch');
    WriteLn('C1_CAPTURE exception=', Ord(RaiseError), ' target_rows=', F.SqlCount);
    Flush(Output);
  finally F.Free end;
end;
procedure TC1CaptureTests.RejectedEnqueue;
begin Probe(False) end;
procedure TC1CaptureTests.ExceptionDuringEnqueue;
begin Probe(True) end;
procedure TC1CaptureSuite.Reproduction;
begin AddCase(TC1CaptureTests) end;

procedure TC1ResolutionTests.VerifiedNonApplication;
var F: TRetryFixture; ID: TID; R: TOrmLabMemoryItem; Data, Saved: RawUtf8;
    Gen, Gen2: Int64; BeforeCalls: Integer;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('first', 10);
    F.Orm.Reject := True;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Rejected flush');
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'Snapshot available');
    Check(Gen > 0, 'Positive token');
    Check(Pos('first', Data) > 0, 'Captured payload');
    Saved := Data;
    Data[1] := 'X';
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, Gen2), 'Snapshot still available');
    Check((Gen = Gen2) and (Data = Saved), 'Caller cannot mutate retained data');
    Check(F.SqlCount = 0, 'Verified non-application');
    F.Orm.Reject := False;
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(ID, R), 'Source retrieve');
      R.Amount := 20;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'New mutation while unresolved');
    finally R.Free end;
    Check(not F.Memory.Storage.TrackChangesResolve(Gen + 1, False), 'Wrong token rejected');
    Check(F.Memory.Storage.TrackChangesResolve(Gen, False), 'Authorize verified non-application');
    BeforeCalls := F.Orm.BatchCalls;
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Explicit retry succeeds');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'One replay');
    Check(F.SqlCount('Amount=10') = 1, 'Replay retained old payload');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Later dirty update flushes');
    Check(F.SqlCount('Amount=20') = 1, 'Newer change preserved');
    Check(F.SqlCount = 1, 'Exact SQL count');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen2), 'No unresolved snapshot');
  finally F.Free end;
end;
procedure TC1ResolutionTests.VerifiedApplication;
var F: TRetryFixture; Data: RawUtf8; Gen: Int64; BeforeCalls: Integer;
begin
  F := TRetryFixture.Create;
  try
    F.Memory.Add('reply-lost', 71);
    F.Orm.LoseReply := True;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Lost reply');
    RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'Snapshot available');
    Check(Pos('reply-lost', Data) > 0, 'Snapshot survives in-place batch parsing');
    Check(F.SqlCount('Amount=71') = 1, 'Verified application');
    F.Orm.LoseReply := False;
    BeforeCalls := F.Orm.BatchCalls;
    Check(not F.Memory.Storage.TrackChangesAndFlush, 'Unresolved blocks replay');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No duplicate submission');
    Check(F.Memory.Storage.TrackChangesResolve(Gen, True), 'Confirm externally verified application');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'No pending changes');
    Check(F.Orm.BatchCalls = BeforeCalls, 'No replay after confirmation');
    Check(F.SqlCount = 1, 'Exact row count');
    Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'Snapshot released');
  finally F.Free end;
end;
procedure TC1ResolutionTests.ReconciledPartialApplication;
var F: TRetryFixture; A,B: TID; R: TOrmLabMemoryItem; Gen: Int64;
    Data: RawUtf8; BeforeCalls: Integer;
begin
  F := TRetryFixture.Create;
  try
    A := F.Memory.Add('kept', 10);
    B := F.Memory.Add('removed', 20);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed');
    F.Orm.DB.Execute('CREATE TRIGGER LabRejectUpdate BEFORE UPDATE ON LabMemoryItem ' +
      'WHEN NEW.Amount=99 BEGIN SELECT RAISE(ABORT, ''lab reject update''); END');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(A, R), 'Source retrieve');
      R.Amount := 99;
      RequireMemory(F.Memory.Server.Orm.Update(R), 'Source update');
      RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem, B), 'Source delete');
      Check(not F.Memory.Storage.TrackChangesAndFlush, 'Partial failure exposed');
      RequireMemory(F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'Partial snapshot retained');
      Check(F.SqlCount('ID=' + Int64ToUtf8(B)) = 0, 'Delete already applied');
      Check(F.SqlCount('ID=' + Int64ToUtf8(A) + ' AND Amount=10') = 1, 'Update not applied');
      F.Orm.DB.Execute('DROP TRIGGER LabRejectUpdate');
      // Deliberate external reconciliation, not automatic retry.
      RequireMemory(F.Target.Orm.Update(R), 'Reconcile rejected update');
      Check(F.SqlCount('ID=' + Int64ToUtf8(A) + ' AND Amount=99') = 1, 'Reconciled exact payload');
      Check(F.SqlCount = 1, 'Reconciled exact count');
      BeforeCalls := F.Orm.BatchCalls;
      Check(F.Memory.Storage.TrackChangesResolve(Gen, True), 'All effects verified');
      Check(F.Memory.Storage.TrackChangesAndFlush, 'Resolved batch released');
      Check(F.Orm.BatchCalls = BeforeCalls, 'No replay of applied delete');
      Check(not F.Memory.Storage.TrackChangesUnresolved(Data, Gen), 'No unresolved snapshot');
    finally R.Free end;
  finally F.Free end;
end;
procedure TC1ResolutionSuite.Reproduction;
begin AddCase(TC1ResolutionTests) end;
{$endif}

procedure TLostReplyTests.AppliedButReplyLost;
var F: TRetryFixture; ID: TID; Q: RawUtf8; BeforeCalls: Integer; Ok: Boolean;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('reply-lost', 71);
    Q := 'ID=' + Int64ToUtf8(ID) + ' AND LabelText=''reply-lost'' AND Amount=71';
    F.Orm.LoseReply := True;
    BeforeCalls := F.Orm.BatchCalls;
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    Check(not Ok, 'Lost acknowledgement exposed as failure');
    Check(F.Orm.BatchCalls = BeforeCalls + 1, 'One submission');
    Check(F.Orm.LostReplies = 1, 'Underlying send succeeded before response loss');
    Check(F.SqlCount(Q) = 1, 'Exact SQL effect already present');
    Check(not F.Orm.DB.TransactionActive, 'No transaction left active');
    F.Orm.LoseReply := False;
    BeforeCalls := F.Orm.BatchCalls;
    Ok := F.Memory.Storage.TrackChangesAndFlush;
    Check(Ok, 'Current second flush returns success');
    Check(F.SqlCount = 1, 'No duplicate row');
    Check(F.SqlCount(Q) = 1, 'Exact payload unchanged');
    // Characterize, do not prescribe, whether a second submission occurred.
    WriteLn('REPLY_LOST retry_success=', Ord(Ok), ' retry_calls=',
      F.Orm.BatchCalls - BeforeCalls, ' target_rows=', F.SqlCount);
    Flush(Output);
  finally F.Free end;
end;
procedure TRetryMixedSuite.Reproduction;
begin AddCase(TRetryMixedTests) end;
procedure TLostReplySuite.Reproduction;
begin AddCase(TLostReplyTests) end;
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
    MaybeEnableDirtyIndex(M.Storage);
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
// Byte-level oracle independent of mORMot FieldBitGet/IsZero.
procedure ReportMask(const Stage: string; const Bits: TFieldBits);
var I: Integer; S: string;
begin
  S := '';
  for I := 0 to SizeOf(Bits)-1 do
    S := S + IntToHex(PByte(PtrUInt(@Bits)+PtrUInt(I))^, 2);
  WriteLn('MASK ', Stage, ' bytes=', S);
  Flush(Output);
end;
procedure ExpectedAmountMask(out Bits: TFieldBits);
begin
  // Synthetic class has LabelText at bit 0 and Amount at bit 1.
  FillChar(Bits, SizeOf(Bits), 0);
  PByte(@Bits)^ := 2;
end;
procedure TEngineMaskTests.JsonUpdateAndUnion;
var F: TRetryFixture; ID: TID; TableIndex: Integer; Index: PtrInt;
    Resident: TOrmLabMemoryItem; Expected, Actual: TFieldBits;
  procedure VerifyMask(ByteMask: Byte);
  begin
    F.Memory.Storage.StorageLock(False);
    try
      Index := F.Memory.Storage.IDToIndex(ID);
      RequireMemory(Index >= 0, 'Resident exists');
      Resident := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
      FillChar(Expected, SizeOf(Expected), 0);
      PByte(@Expected)^ := ByteMask;
      Actual := Resident.TrackedFields;
      ReportMask('engine-update', Actual);
      Check(SysUtils.CompareMem(@Actual, @Expected, SizeOf(Actual)), 'Exact EngineUpdate dirty mask');
    finally F.Memory.Storage.StorageUnlock end;
  end;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('original', 1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    TableIndex := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    VerifyMask(0);
    Check(F.Memory.Storage.EngineUpdate(TableIndex, ID, '{"Amount":2}'), 'EngineUpdate Amount');
    VerifyMask(2);
    Check(F.Memory.Storage.EngineUpdate(TableIndex, ID, '{"LabelText":"changed"}'), 'EngineUpdate LabelText');
    VerifyMask(3);
    Check(F.Memory.Storage.EngineUpdate(TableIndex, ID, '{"Amount":3}'), 'EngineUpdate repeated Amount');
    VerifyMask(3);
    Check(F.SqlCount('ID='+Int64ToUtf8(ID)+' AND Amount=1 AND LabelText=''original''')=1,
      'Destination unchanged before flush');
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Flush union of JSON changes');
    Check(F.SqlCount('ID='+Int64ToUtf8(ID)+' AND Amount=3 AND LabelText=''changed''')=1,
      'Exact accumulated SQL payload');
    VerifyMask(0);
    Check(F.SqlCount=1, 'Exact SQL cardinality');
  finally F.Free end;
end;
procedure TEngineMaskTests.UntrackedUpdate;
var F: TRetryFixture; ID: TID; R: TOrmLabMemoryItem; TableIndex: Integer;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('original', 1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    F.Memory.Storage.TrackChanges(nil, nil);
    TableIndex := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    Check(F.Memory.Storage.EngineUpdate(TableIndex, ID, '{"Amount":7}'), 'Untracked EngineUpdate');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Memory.Server.Orm.Retrieve(ID, R), 'Source retrieve');
      Check(R.Amount=7, 'Untracked source updated');
      Check(R.LabelText='original', 'Unselected source field preserved');
    finally R.Free end;
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Disabled tracking flush');
    Check(F.SqlCount('ID='+Int64ToUtf8(ID)+' AND Amount=1 AND LabelText=''original''')=1,
      'Disabled tracking leaves destination unchanged');
  finally F.Free end;
end;
procedure TEngineMaskSuite.Reproduction;
begin AddCase(TEngineMaskTests) end;

procedure TMaskDirectTests.DirectDirtyUnion;
var F: TRetryFixture; ID: TID; Index: PtrInt; R: TOrmLabMemoryItem;
    Amount, LabelMask, Expected, Actual: TFieldBits;
  procedure Verify(ByteMask: Byte; const Stage: string);
  begin
    FillChar(Expected, SizeOf(Expected), 0);
    PByte(@Expected)^ := ByteMask;
    Actual := R.TrackedFields;
    ReportMask(Stage, Actual);
    Check(SysUtils.CompareMem(@Actual, @Expected, SizeOf(Actual)), Stage);
  end;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('original', 1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    ExpectedAmountMask(Amount);
    FillChar(LabelMask, SizeOf(LabelMask), 0);
    PByte(@LabelMask)^ := 1;
    F.Memory.Storage.StorageLock(True);
    try
      Index := F.Memory.Storage.IDToIndex(ID);
      RequireMemory(Index >= 0, 'Resident exists');
      R := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
      Verify(0, 'direct-clean');
      R.Amount := 2;
      F.Memory.Storage.TrackChangeUpdated(R, Amount);
      Verify(2, 'direct-amount');
      R.LabelText := 'changed';
      F.Memory.Storage.TrackChangeUpdated(R, LabelMask);
      Verify(3, 'direct-union');
      F.Memory.Storage.TrackChangeUpdated(R, Amount);
      Verify(3, 'direct-idempotent');
    finally F.Memory.Storage.StorageUnlock end;
    Check(F.Memory.Storage.TrackChangesAndFlush, 'Direct union flush');
    Check(F.SqlCount('ID='+Int64ToUtf8(ID)+' AND Amount=2 AND LabelText=''changed''')=1,
      'Direct union persisted exact payload');
  finally F.Free end;
end;
procedure TMaskDirectTests.DirectUpdateOne;
var F: TRetryFixture; ID: TID; Index: PtrInt; R, Resident: TOrmLabMemoryItem;
    Expected, Actual: TFieldBits;
begin
  F := TRetryFixture.Create;
  try
    ID := F.Memory.Add('original', 1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    ExpectedAmountMask(Expected);
    R := TOrmLabMemoryItem.Create;
    try
      R.IDValue := ID;
      R.Amount := 3;
      R.LabelText := 'must-not-copy';
      Check(F.Memory.Storage.UpdateOne(R, Expected, ''), 'Direct UpdateOne');
      F.Memory.Storage.StorageLock(False);
      try
        Index := F.Memory.Storage.IDToIndex(ID);
        RequireMemory(Index >= 0, 'Resident exists');
        Resident := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
        Actual := Resident.TrackedFields;
        ReportMask('updateone-resident', Actual);
        Check(SysUtils.CompareMem(@Actual, @Expected, SizeOf(Actual)), 'UpdateOne exact dirty mask');
        Check(Resident.Amount=3, 'UpdateOne resident amount');
        Check(Resident.LabelText='original', 'UpdateOne preserves unselected field');
      finally F.Memory.Storage.StorageUnlock end;
      Check(F.Memory.Storage.TrackChangesAndFlush, 'UpdateOne flush');
      Check(F.SqlCount('ID='+Int64ToUtf8(ID)+' AND Amount=3 AND LabelText=''original''')=1,
        'UpdateOne exact SQL payload');
    finally R.Free end;
  finally F.Free end;
end;
procedure TMaskDirectSuite.Reproduction;
begin AddCase(TMaskDirectTests) end;

procedure TMaskDiagnosticTests.ParseAndIntersect;
var R: TOrmLabMemoryItem; Bits, Ref, Intersected: TFieldBits; I: Integer;
begin
  R := TOrmLabMemoryItem.Create;
  try
    ExpectedAmountMask(Ref);
    for I := 1 to 10 do
    begin
      FillChar(Bits, SizeOf(Bits), I*17);
      R.FillFrom(RawUtf8('{"Amount":123}'), @Bits);
      ReportMask('parsed', Bits);
      Check(SysUtils.CompareMem(@Bits, @Ref, SizeOf(Bits)), 'JSON parse exact bitset');
      Check(R.Amount = 123, 'JSON payload');
      Intersected := Bits * R.Orm.CopiableFieldsBits;
      ReportMask('intersected', Intersected);
      Check(SysUtils.CompareMem(@Intersected, @Ref, SizeOf(Bits)),
        'Intersection preserves Amount bit');
    end;
  finally R.Free end;
end;
procedure TMaskDiagnosticTests.ExplicitBatchEncoding;
var F: TRetryFixture; R: TOrmLabMemoryItem; B: TRestBatch;
    Bits, Ref: TFieldBits; Data: RawUtf8; I: Integer;
begin
  F := TRetryFixture.Create;
  try
    R := TOrmLabMemoryItem.Create;
    try
      R.IDValue := 1;
      R.LabelText := 'fixed';
      R.Amount := 123;
      ExpectedAmountMask(Ref);
      RequireMemory(R.Orm.FieldBitsFromCsv('Amount', Bits), 'Amount RTTI field');
      ReportMask('csv', Bits);
      Check(SysUtils.CompareMem(@Bits, @Ref, SizeOf(Bits)), 'CSV exact bitset');
      for I := 1 to 10 do
      begin
        B := TRestBatch.Create(F.Target.Orm, TOrmLabMemoryItem);
        try
          Data := '';
          Check(B.Update(R, Ref, True) = 0, 'Explicit update enqueue');
          RequireMemory(B.PrepareForSending(Data), 'Serialize');
          WriteLn('MASK_BATCH ', Data);
          Flush(Output);
          Check(Pos('"u02",[1,123]', Data) > 0, 'Exact wire field mask and value');
        finally B.Free end;
      end;
    finally R.Free end;
  finally F.Free end;
end;
procedure TMaskDiagnosticTests.ResidentTracking;
var F: TRetryFixture; R, Resident: TOrmLabMemoryItem;
    Ref, Actual: TFieldBits; I, J: Integer; Index: PtrInt; IDs: TIDDynArray;
    Ok: Boolean;
begin
  F := TRetryFixture.Create;
  try
    SetLength(IDs, 10);
    for I := 0 to High(IDs) do
      IDs[I] := F.Memory.Add('fixed', I+1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    ExpectedAmountMask(Ref);
    R := TOrmLabMemoryItem.Create;
    try
      for I := 0 to High(IDs) do
      begin
        RequireMemory(F.Memory.Server.Orm.Retrieve(IDs[I], R), 'Source retrieve');
        R.Amount := 1001+I;
        RequireMemory(F.Memory.Server.Orm.Update(R, RawUtf8('Amount'), True), 'Explicit source update');
        F.Memory.Storage.StorageLock(False);
        try
          Index := F.Memory.Storage.IDToIndex(IDs[I]);
          RequireMemory(Index >= 0, 'Resident exists');
          Resident := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
          Actual := Resident.TrackedFields;
          ReportMask('resident-after-update', Actual);
          Check(Resident.Amount = 1001+I, 'Exact resident amount');
          Check(Resident.LabelText = 'fixed', 'Exact resident label');
          Check(SysUtils.CompareMem(@Actual, @Ref, SizeOf(Actual)), 'Exact resident dirty mask');
        finally F.Memory.Storage.StorageUnlock end;
      end;
      F.Orm.TraceBatch := True;
      Ok := F.Memory.Storage.TrackChangesAndFlush;
      Check(Ok, 'Explicit dirty flush');
      J := 0;
      for I := 0 to High(IDs) do
        if F.SqlCount('ID='+Int64ToUtf8(IDs[I])+
          ' AND Amount='+Int64ToUtf8(1001+I)+' AND LabelText=''fixed''') = 1 then
          Inc(J);
      Check(J = Length(IDs), 'Exact destination identities and amounts');
      Check(F.SqlCount = Length(IDs), 'Exact SQL cardinality');
    finally R.Free end;
  finally F.Free end;
end;
procedure TMaskDiagnosticSuite.Reproduction;
begin AddCase(TMaskDiagnosticTests) end;

// Release-only performance experiment. Correctness oracles remain native.
procedure RunFlushBenchmark(N: Integer; Diagnostic, Observe: Boolean;
  PositionOrder: Integer);
const
  PositionOrders: array[0..5,0..2] of Byte =
    ((0,1,2), (0,2,1), (1,0,2), (1,2,0), (2,0,1), (2,1,0));
  PositionNames: array[0..2] of string =
    ('single-first', 'single-middle', 'single-last');
var M: TMemoryFixture; Target: TRestServer; R: TOrmLabMemoryItem;
    Engine: TRestOrmServerDB;
    I,K,MiddleID,Step,Scenario,DirtyID,DirtyOffset: Integer;
    T0,T1,InsertUs,SparseUs,DenseUs,IdleUs: Int64;
    FirstDirtyUs,MiddleDirtyUs,LastDirtyUs,SparseTailUs: Int64;
    PositionTimes: array[0..2] of Int64;
    ExpectedAmount,V: RawUtf8;
    SparseOrder: string;
  procedure VerifyRows(const AmountExpr: RawUtf8);
  var Actual: Int64; Predicate: RawUtf8;
  begin
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem', Actual);
    RequireMemory(Actual=N, 'Exact SQL cardinality');
    Predicate := 'ID BETWEEN 1 AND '+Int64ToUtf8(N)+
      ' AND LabelText=(''row-'' || ID) AND Amount=(' + AmountExpr + ')';
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem WHERE ' + Predicate, Actual);
    RequireMemory(Actual=N, 'Exact SQL identities and payloads');
    RequireMemory(not Engine.DB.TransactionActive, 'No active SQL transaction');
  end;
  procedure MemoryReport(const Phase: string);
  var F: TextFile; S: string;
  begin
    AssignFile(F, '/proc/self/status');
    Reset(F);
    try
      while not Eof(F) do
      begin
        ReadLn(F, S);
        if (Pos('VmRSS:', S)=1) or (Pos('VmHWM:', S)=1) then
          WriteLn('BENCH_MEMORY ', Phase, ' ', S);
      end;
    finally CloseFile(F) end;
  end;
  procedure UpdateRowsRange(FirstID, Count, Offset: Integer);
  var J,ID: Integer;
  begin
    for J := 0 to Count-1 do
    begin
      ID := FirstID+J;
      RequireMemory(M.Server.Orm.Retrieve(ID, R), 'Source retrieve');
      R.Amount := Int64(ID)+Offset;
      RequireMemory(M.Server.Orm.Update(R), 'Source update');
    end;
  end;
  procedure UpdateRows(Count, Offset: Integer);
  begin
    UpdateRowsRange(1, Count, Offset);
  end;
  procedure UpdateRow(ID, Offset: Integer);
  begin
    UpdateRowsRange(ID, 1, Offset);
  end;
  {$ifdef RESTMEMORY_PROFILE}
  procedure CalibrateProfileClock;
  var I: Integer; A, B, StartUs, EndUs, MaxDelta: Int64; NonZero: Integer;
  begin
    MaxDelta := 0;
    NonZero := 0;
    QueryPerformanceMicroSeconds(StartUs);
    for I := 1 to 10000 do
    begin
      QueryPerformanceMicroSeconds(A);
      QueryPerformanceMicroSeconds(B);
      if B>A then Inc(NonZero);
      if B-A>MaxDelta then MaxDelta := B-A;
      RequireMemory(B>=A, 'Monotonic profile clock');
    end;
    QueryPerformanceMicroSeconds(EndUs);
    WriteLn('PROFILE_CLOCK pairs=10000 elapsed_us=', EndUs-StartUs,
      ' nonzero=', NonZero, ' max_pair_us=', MaxDelta);
  end;
  procedure ProfileReport(const Workload: string; ExternalUs: Int64);
  const
    Names: array[TRestMemoryProfilePhase] of string =
      ('other', 'admission_wait', 'admission_hold', 'capture_wait',
       'discovery', 'batch_setup', 'delete', 'add', 'update', 'finalize',
       'publish', 'clear', 'capture_unlock', 'wire_copy', 'send', 'validate',
       'cleanup', 'complete_wait', 'complete_hold', 'done');
  var P: TRestMemoryFlushProfile; Phase: TRestMemoryProfilePhase;
      Sum, Prefix, PassVisits, ExpectedDirty: Int64;
  begin
    P := RestMemoryLastFlushProfile;
    RequireMemory(P.Succeeded and not P.Replay, 'Profile success');
    Sum := 0;
    for Phase := Low(TRestMemoryProfilePhase) to High(TRestMemoryProfilePhase) do
    begin
      RequireMemory(P.ElapsedUs[Phase] >= 0, 'Nonnegative phase time');
      Inc(Sum, P.ElapsedUs[Phase]);
    end;
    RequireMemory(Sum=P.TotalUs, 'Profile phase reconciliation');
    RequireMemory(P.Rows=N, 'Profile row count');
    RequireMemory(P.Deleted=0, 'No deletes in position benchmark');
    Prefix := 0;
    ExpectedDirty := 1;
    if (Workload='insert') or (Workload='dense') then
      ExpectedDirty := N
    else if (Workload='sparse-head') or (Workload='sparse-tail') then
      ExpectedDirty := K;
    if Workload='sparse-tail' then Prefix := N-K
    else if Workload='single-middle' then Prefix := N div 2
    else if Workload='single-last' then Prefix := N-1;
    if Workload='idle-last' then
    begin
      RequireMemory(not P.Captured and (P.DiscoveryVisits=N) and
        (P.AddVisits=0) and (P.UpdateVisits=0) and (P.ClearVisits=0) and
        (P.PayloadBytes=0) and (P.Added=0) and (P.Updated=0) and
        (P.ExpectedResizeCalls=0), 'Idle profile counts');
    end
    else
    begin
      PassVisits := N-Prefix;
      RequireMemory(P.Captured and (P.DiscoveryVisits=Prefix+1) and
        (P.AddVisits=PassVisits) and (P.UpdateVisits=PassVisits) and
        (P.ClearVisits=PassVisits), 'Captured profile visits');
      RequireMemory((P.Added+P.Updated=ExpectedDirty) and
        (P.PayloadBytes>0) and (P.ExpectedCapacity>=ExpectedDirty),
        'Captured profile operation counts');
      RequireMemory(P.ExpectedResizeCalls=P.ExpectedGrows+2,
        'Expected resize requests');
      if Workload='insert' then
        RequireMemory((P.Added=N) and (P.Updated=0), 'Insert classification')
      else
        RequireMemory((P.Added=0) and (P.Updated=ExpectedDirty),
          'Update classification');
    end;
    Write('RESTMEMORY_PROFILE workload=', Workload, ' rows=', P.Rows,
      ' total_us=', P.TotalUs, ' external_us=', ExternalUs,
      ' discovery_visits=', P.DiscoveryVisits, ' add_visits=', P.AddVisits,
      ' update_visits=', P.UpdateVisits, ' clear_visits=', P.ClearVisits,
      ' added=', P.Added, ' updated=', P.Updated, ' deleted=', P.Deleted,
      ' expected_grows=', P.ExpectedGrows, ' expected_capacity=', P.ExpectedCapacity,
      ' expected_resize_calls=', P.ExpectedResizeCalls,
      ' expected_resize_us=', P.ExpectedResizeUs,
      ' payload_bytes=', P.PayloadBytes);
    for Phase := Low(TRestMemoryProfilePhase) to High(TRestMemoryProfilePhase) do
      Write(' ', Names[Phase], '_us=', P.ElapsedUs[Phase]);
    WriteLn;
  end;
  {$endif}
  function MeasureFlush(const Phase: string): Int64;
  var StartUs, EndUs: Int64; Ok: Boolean;
  begin
    QueryPerformanceMicroSeconds(StartUs);
    Ok := M.Storage.TrackChangesAndFlush;
    QueryPerformanceMicroSeconds(EndUs);
    if Diagnostic or not Ok then
    begin
      WriteLn('DIAG_FLUSH phase=', Phase, ' success=', Ord(Ok),
        ' elapsed_us=', EndUs-StartUs);
      if not Ok then
      begin
        WriteLn('DIAG_SQL_EXCEPTION ', Engine.StatementLastException);
        WriteLn('DIAG_TRANSACTION_ACTIVE ', Ord(Engine.DB.TransactionActive));
      end;
      Flush(Output);
    end;
    RequireMemory(Ok, 'Flush failed: '+Phase);
    Result := EndUs-StartUs;
    {$ifdef RESTMEMORY_PROFILE}
    ProfileReport(Phase, Result);
    {$endif}
  end;
  procedure MeasureSparseHead;
  begin
    UpdateRowsRange(1,K,N);
    SparseUs := MeasureFlush('sparse-head');
    ExpectedAmount := 'CASE WHEN ID<='+Int64ToUtf8(K)+
      ' THEN ID+'+Int64ToUtf8(N)+' ELSE ('+ExpectedAmount+') END';
    VerifyRows(ExpectedAmount);
    MemoryReport('after_sparse_head');
  end;
  procedure MeasureSparseTail;
  begin
    UpdateRowsRange(N-K+1,K,6*N);
    SparseTailUs := MeasureFlush('sparse-tail');
    ExpectedAmount := 'CASE WHEN ID>='+Int64ToUtf8(N-K+1)+
      ' THEN ID+'+Int64ToUtf8(6*N)+' ELSE ('+ExpectedAmount+') END';
    VerifyRows(ExpectedAmount);
    MemoryReport('after_sparse_tail');
  end;
begin
  M := nil;
  Target := nil;
  R := nil;
  try
    if Diagnostic then
    begin
      TSynLog.Family.DestinationPath := IncludeTrailingPathDelimiter(GetCurrentDir);
      TSynLog.Family.CustomFileName := 'flush-diagnostic';
      TSynLog.Family.Level := LOG_VERBOSE;
    end;
    M := TMemoryFixture.Create;
    if Observe then
      Target := TRejectDeleteServer.CreateWithOwnModel([TOrmLabMemoryItem], False)
    else
      Target := TRestServerDB.CreateWithOwnModel([TOrmLabMemoryItem], False);
    Engine := Target.OrmInstance as TRestOrmServerDB;
    if Observe then
      TRejectDeleteOrm(Engine).TraceBatch := True;
    if Diagnostic then
    begin
      Target.LogClass := TSynLog;
      M.Server.LogClass := TSynLog;
      Engine.DB.Log := TSynLog;
    end
    else
    begin
      Target.LogClass := TSynLog.Void;
      M.Server.LogClass := TSynLog.Void;
    end;
    Target.Server.CreateMissingTables;
    Engine.DB.Execute('SELECT sqlite_version()', V);
    WriteLn('SQLITE_VERSION ', V);
    Engine.DB.Execute('SELECT sqlite_source_id()', V);
    WriteLn('SQLITE_SOURCE_ID ', V);
    Flush(Output);
    {$ifdef RESTMEMORY_PROFILE}
    CalibrateProfileClock;
    {$endif}
    M.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, Target.Orm);
    MaybeEnableDirtyIndex(M.Storage);
    R := TOrmLabMemoryItem.Create;
    K := N div 100;
    MiddleID := (N div 2)+1;
    for I := 1 to N do
      RequireMemory(M.Add('row-'+Int64ToUtf8(I), I)=I, 'Synthetic sequential ID');
    RequireMemory(M.Storage.Count=N, 'Source cardinality');
    MemoryReport('before_insert');
    InsertUs := MeasureFlush('insert');
    ExpectedAmount := 'ID';
    VerifyRows(ExpectedAmount);
    MemoryReport('after_insert');

    // Balance sparse-head and sparse-tail order across the six order slots.
    if (PositionOrder mod 2)=0 then
    begin
      MeasureSparseHead;
      MeasureSparseTail;
    end
    else
    begin
      MeasureSparseTail;
      MeasureSparseHead;
    end;

    // Dense workload remains a separate full-table update.
    UpdateRows(N,2*N);
    DenseUs := MeasureFlush('dense');
    ExpectedAmount := 'ID+'+Int64ToUtf8(2*N);
    VerifyRows(ExpectedAmount);
    MemoryReport('after_dense');

    // Rotate first/middle/last order across repetitions to avoid phase-order bias.
    for Step := 0 to 2 do
    begin
      Scenario := PositionOrders[PositionOrder,Step];
      case Scenario of
        0:
          begin DirtyID := 1; DirtyOffset := 3*N end;
        1:
          begin DirtyID := MiddleID; DirtyOffset := 4*N end;
      else
        begin DirtyID := N; DirtyOffset := 5*N end;
      end;
      UpdateRow(DirtyID,DirtyOffset);
      PositionTimes[Scenario] := MeasureFlush(PositionNames[Scenario]);
      ExpectedAmount := 'CASE WHEN ID='+Int64ToUtf8(DirtyID)+
        ' THEN '+Int64ToUtf8(DirtyID+DirtyOffset)+
        ' ELSE ('+ExpectedAmount+') END';
      VerifyRows(ExpectedAmount);
    end;
    FirstDirtyUs := PositionTimes[0];
    MiddleDirtyUs := PositionTimes[1];
    LastDirtyUs := PositionTimes[2];

    QueryPerformanceMicroSeconds(T0);
    for I := 1 to 100 do
      RequireMemory(M.Storage.TrackChangesAndFlush, 'Clean flush success');
    QueryPerformanceMicroSeconds(T1);
    IdleUs := T1-T0;
    {$ifdef RESTMEMORY_PROFILE}
    // Last of 100 idle calls only; outer aggregate is reported separately.
    ProfileReport('idle-last', -1);
    {$endif}
    VerifyRows(ExpectedAmount);
    MemoryReport('after_idle');

    WriteLn('FLUSH_BENCH rows=',N,' sparse_rows=',K,' insert_us=',InsertUs,
      ' sparse_us=',SparseUs,' dense_us=',DenseUs,' idle100_us=',IdleUs);
    WriteLn('FLUSH_POSITION_BENCH rows=',N,' first_dirty_us=',FirstDirtyUs,
      ' middle_dirty_us=',MiddleDirtyUs,' last_dirty_us=',LastDirtyUs,
      ' sparse_tail_us=',SparseTailUs);
    if (PositionOrder mod 2)=0 then SparseOrder := 'head-tail'
    else SparseOrder := 'tail-head';
    WriteLn('FLUSH_ORDER order=',PositionOrder,' positions=',
      PositionNames[PositionOrders[PositionOrder,0]],',',
      PositionNames[PositionOrders[PositionOrder,1]],',',
      PositionNames[PositionOrders[PositionOrder,2]],
      ' sparse=',SparseOrder);
    Flush(Output);
  finally
    R.Free;
    M.Free; // tracked destination remains alive until source released
    Target.Free;
  end;
end;

// C4-04B: deterministic distributions, external flush timing and SQL oracle.
procedure ReportPeakRSS(const Phase: string);
var F: TextFile; Line: string;
begin
  AssignFile(F, '/proc/self/status');
  Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F, Line);
      if Pos('VmHWM:', Line)=1 then
        WriteLn(Phase, ' ', Line);
    end;
  finally CloseFile(F) end;
end;

procedure RunRealisticBenchmark(N, Seed, Slot: Integer);
const
  Density: array[0..5] of Integer = (1, 10, 25, 50, 100, 500); // per thousand
  Names: array[0..2] of string = ('random', 'clustered', 'alternating');
var
  M: TMemoryFixture;
  Target: TRestServer;
  Engine: TRestOrmServerDB;
  R: TOrmLabMemoryItem;
  IDs, Pool: array of Integer;
  Seen: array of Byte;
  I, J, K, Step, Scenario, Kind, D, ID, Q, C, L, H, StartID, PosID: Integer;
  State, Digest: UInt64;
  T0, T1, MutationUs, FlushUs, Actual, Offset: Int64;
  V, SQL: RawUtf8;
  Ok: Boolean;
  function NextIndex(Bound: Integer): Integer;
  begin
    // 32-bit LCG, explicit modulo via mask; intermediate fits in UInt64.
    State := (State * 1664525 + 1013904223) and UInt64($ffffffff);
    Result := Integer(State mod UInt64(Bound));
  end;
  procedure VerifyOracle;
  begin
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem', Actual);
    RequireMemory(Actual=N, 'Target cardinality');
    Engine.DB.Execute('SELECT count(*) FROM ExpectedC4B', Actual);
    RequireMemory(Actual=N, 'Oracle cardinality');
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem t JOIN ExpectedC4B e '+
      'ON t.ID=e.ID WHERE t.Amount=e.Amount AND t.LabelText=(''row-'' || t.ID)', Actual);
    RequireMemory(Actual=N, 'Exact SQL identities and payloads');
    RequireMemory(not Engine.DB.TransactionActive, 'No active SQL transaction');
  end;
begin
  M := nil;
  Target := nil;
  R := nil;
  try
    M := TMemoryFixture.Create;
    Target := TRestServerDB.CreateWithOwnModel([TOrmLabMemoryItem], False);
    Engine := Target.OrmInstance as TRestOrmServerDB;
    Target.LogClass := TSynLog.Void;
    M.Server.LogClass := TSynLog.Void;
    Target.Server.CreateMissingTables;
    Engine.DB.Execute('SELECT sqlite_source_id()', V);
    WriteLn('SQLITE_SOURCE_ID ', V);
    M.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, Target.Orm);
    MaybeEnableDirtyIndex(M.Storage);
    R := TOrmLabMemoryItem.Create;
    for I := 1 to N do
      RequireMemory(M.Add('row-'+Int64ToUtf8(I), I)=I, 'Seed ID');
    RequireMemory(M.Storage.Count=N, 'Source cardinality');
    RequireMemory(M.Storage.TrackChangesAndFlush, 'Seed flush');
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem WHERE ID BETWEEN 1 AND '+
      Int64ToUtf8(N)+' AND Amount=ID AND LabelText=(''row-'' || ID)', Actual);
    RequireMemory(Actual=N, 'Seed SQL values');
    Engine.DB.Execute('CREATE TEMP TABLE ExpectedC4B (ID INTEGER PRIMARY KEY, Amount INTEGER NOT NULL)');
    Engine.DB.Execute('INSERT INTO ExpectedC4B SELECT ID, ID FROM LabMemoryItem');
    VerifyOracle;
    SetLength(Seen,N);
    SetLength(Pool,N);
    for Step := 0 to 17 do
    begin
      Scenario := (Step+Slot) mod 18;
      Kind := Scenario div 6;
      D := Density[Scenario mod 6];
      K := N div 1000 * D;
      SetLength(IDs,K);
      State := UInt64(Seed)*16 + UInt64(Scenario+1);
      case Kind of
        0: begin // Partial Fisher-Yates: sample without replacement.
          for I := 0 to N-1 do Pool[I] := I+1;
          for I := 0 to K-1 do
          begin
            J := I+NextIndex(N-I);
            ID := Pool[J]; Pool[J] := Pool[I]; Pool[I] := ID;
            IDs[I] := ID;
          end;
        end;
        1: begin // Four independently placed, disjoint contiguous clusters.
          PosID := 0;
          for Q := 0 to 3 do
          begin
            L := Q*(N div 4)+1;
            H := (Q+1)*(N div 4);
            C := K div 4;
            if Q<K mod 4 then Inc(C);
            if C=0 then Continue;
            StartID := L+NextIndex(H-L-C+2);
            for I := 0 to C-1 do
            begin
              IDs[PosID] := StartID+I;
              Inc(PosID);
            end;
          end;
          RequireMemory(PosID=K, 'Cluster cardinality');
        end;
        2: begin // Evenly spaced, rotated; literal alternating at 50%.
          StartID := NextIndex(N);
          for I := 0 to K-1 do
            IDs[I] := Integer((Int64(StartID)+Int64(I)*(N div K)) mod N)+1;
        end;
      end;
      FillChar(Seen[0],N,0);
      Digest := 0;
      for I := 0 to K-1 do
      begin
        ID := IDs[I];
        RequireMemory((ID>=1) and (ID<=N), 'Dirty ID bounds');
        RequireMemory(Seen[ID-1]=0, 'Unique dirty ID');
        Seen[ID-1] := 1;
        Digest := (Digest*65599+UInt64(ID)) and UInt64($ffffffff);
      end;
      Offset := Int64(N)*(Scenario+1);
      QueryPerformanceMicroSeconds(T0);
      for I := 0 to K-1 do
      begin
        ID := IDs[I];
        RequireMemory(M.Server.Orm.Retrieve(ID,R), 'Source retrieve');
        R.Amount := Int64(ID)+Offset;
        RequireMemory(M.Server.Orm.Update(R), 'Source update');
      end;
      QueryPerformanceMicroSeconds(T1);
      MutationUs := T1-T0;
      ReportDirtyIndexState(M.Storage,'realistic-before');
      QueryPerformanceMicroSeconds(T0);
      Ok := M.Storage.TrackChangesAndFlush;
      QueryPerformanceMicroSeconds(T1);
      FlushUs := T1-T0;
      RequireMemory(Ok, 'Realistic flush');
      ReportDirtyIndexState(M.Storage,'realistic-after');
      // Outside timed region: independent SQL expected-state transitions,
      // with bounded SQL statements and exact verification of all rows.
      I := 0;
      while I<K do
      begin
        SQL := 'UPDATE ExpectedC4B SET Amount=ID+'+Int64ToUtf8(Offset)+' WHERE ID IN (';
        J := 0;
        while (I<K) and (J<256) do
        begin
          if J>0 then SQL := SQL+',';
          SQL := SQL+Int64ToUtf8(IDs[I]);
          Inc(I); Inc(J);
        end;
        Engine.DB.Execute(SQL+')');
      end;
      VerifyOracle;
      WriteLn('REALISTIC_BENCH rows=',N,' seed=',Seed,' slot=',Slot,
        ' step=',Step,' pattern=',Names[Kind],' density_permille=',D,
        ' dirty=',K,' digest=',Digest,' mutation_us=',MutationUs,' flush_us=',FlushUs);
      Flush(Output);
    end;
    RequireMemory(M.Storage.TrackChangesAndFlush, 'Final clean flush');
    VerifyOracle;
    ReportPeakRSS('REALISTIC_MEMORY');
    WriteLn('REALISTIC_ORACLE PASS scenarios=18');
  finally
    R.Free;
    M.Free;
    Target.Free;
  end;
end;

// Fixed K and mixed lifecycle benchmark; independent SQL predicates.
procedure RunC5FixedMixedBenchmark(N: Integer);
const K = 100; Churn = 16;
var M: TMemoryFixture; Target: TRestServer; Engine: TRestOrmServerDB;
    R: TOrmLabMemoryItem; I, ID, Step: Integer; Actual: Int64;
    T0,T1,WholeStart,WholeEnd,IdleUs,FixedMutationUs,FixedFlushUs: Int64;
    SeedAddUs,SeedFlushUs,SeedTotalUs: Int64;
    MixedUpdateUs,MixedAddUs,MixedDeleteUs,MixedFlushUs,MixedTotalUs: Int64;
    V, DeletedIDs, Predicate: RawUtf8;
    Ok: Boolean;
  procedure Verify(const Clause: RawUtf8);
  begin
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem',Actual);
    RequireMemory(Actual=N,'Fixed/mixed cardinality');
    Engine.DB.Execute('SELECT count(*) FROM LabMemoryItem WHERE LabelText=(''row-'' || ID) AND '+Clause,Actual);
    RequireMemory(Actual=N,'Fixed/mixed exact SQL values');
    RequireMemory(not Engine.DB.TransactionActive,'No active SQL transaction');
  end;
  procedure ChangeRows(Offset: Int64);
  var J,RowID: Integer;
  begin
    for J := 0 to K-1 do
    begin
      RowID := 1+J*Step;
      RequireMemory(M.Server.Orm.Retrieve(RowID,R),'Fixed retrieve');
      R.Amount := Int64(RowID)+Offset;
      RequireMemory(M.Server.Orm.Update(R),'Fixed update');
    end;
  end;
  function MeasureFlush: Int64;
  var A,B: Int64; Success: Boolean;
  begin
    QueryPerformanceMicroSeconds(A);
    Success := M.Storage.TrackChangesAndFlush;
    QueryPerformanceMicroSeconds(B);
    RequireMemory(Success,'Fixed/mixed flush');
    Result := B-A;
  end;
begin
  M := nil; Target := nil; R := nil;
  try
    M := TMemoryFixture.Create;
    Target := TRestServerDB.CreateWithOwnModel([TOrmLabMemoryItem],False);
    Engine := Target.OrmInstance as TRestOrmServerDB;
    Target.LogClass := TSynLog.Void;
    M.Server.LogClass := TSynLog.Void;
    Target.Server.CreateMissingTables;
    Engine.DB.Execute('SELECT sqlite_source_id()',V);
    WriteLn('SQLITE_SOURCE_ID ',V);
    M.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields,Target.Orm);
    MaybeEnableDirtyIndex(M.Storage);
    R := TOrmLabMemoryItem.Create;
    Step := N div K;
    QueryPerformanceMicroSeconds(WholeStart);
    for I := 1 to N do
      RequireMemory(M.Add('row-'+Int64ToUtf8(I),I)=I,'Seed ID');
    QueryPerformanceMicroSeconds(T1);
    SeedAddUs := T1-WholeStart;
    SeedFlushUs := MeasureFlush;
    QueryPerformanceMicroSeconds(WholeEnd);
    SeedTotalUs := WholeEnd-WholeStart;
    Verify('ID BETWEEN 1 AND '+Int64ToUtf8(N)+' AND Amount=ID');
    ReportDirtyIndexState(M.Storage,'idle-before');
    QueryPerformanceMicroSeconds(T0);
    for I := 1 to 100 do
      RequireMemory(M.Storage.TrackChangesAndFlush,'Idle flush');
    QueryPerformanceMicroSeconds(T1);
    IdleUs := T1-T0;
    QueryPerformanceMicroSeconds(T0);
    ChangeRows(N);
    QueryPerformanceMicroSeconds(T1);
    FixedMutationUs := T1-T0;
    ReportDirtyIndexState(M.Storage,'fixed-before');
    FixedFlushUs := MeasureFlush;
    ReportDirtyIndexState(M.Storage,'fixed-after');
    Verify('ID BETWEEN 1 AND '+Int64ToUtf8(N)+' AND Amount=CASE WHEN (ID-1)%'+
      Int64ToUtf8(Step)+'=0 THEN ID+'+Int64ToUtf8(N)+' ELSE ID END');
    // Build the expected delete set outside the timed interval.
    DeletedIDs := '';
    for I := 0 to Churn-1 do
    begin
      if I>0 then DeletedIDs := DeletedIDs+',';
      DeletedIDs := DeletedIDs+Int64ToUtf8(2+I*Step);
    end;
    QueryPerformanceMicroSeconds(WholeStart);
    T0 := WholeStart;
    ChangeRows(Int64(N)*2);
    QueryPerformanceMicroSeconds(T1);
    MixedUpdateUs := T1-T0;
    QueryPerformanceMicroSeconds(T0);
    for I := 1 to Churn do
    begin
      ID := N+I;
      RequireMemory(M.Add('row-'+Int64ToUtf8(ID),ID)=ID,'Mixed add');
    end;
    QueryPerformanceMicroSeconds(T1);
    MixedAddUs := T1-T0;
    QueryPerformanceMicroSeconds(T0);
    for I := 0 to Churn-1 do
      RequireMemory(M.Server.Orm.Delete(TOrmLabMemoryItem,2+I*Step),'Mixed delete');
    QueryPerformanceMicroSeconds(T1);
    MixedDeleteUs := T1-T0;
    // Keep diagnostic output outside the combined timed interval.
    MixedFlushUs := MeasureFlush;
    QueryPerformanceMicroSeconds(WholeEnd);
    MixedTotalUs := WholeEnd-WholeStart;
    ReportDirtyIndexState(M.Storage,'mixed-after');
    Predicate := '((ID BETWEEN 1 AND '+Int64ToUtf8(N)+' AND ID NOT IN ('+
      DeletedIDs+')) OR ID BETWEEN '+Int64ToUtf8(N+1)+' AND '+Int64ToUtf8(N+Churn)+
      ') AND Amount=CASE WHEN ID<='+Int64ToUtf8(N)+' AND (ID-1)%'+
      Int64ToUtf8(Step)+'=0 THEN ID+'+Int64ToUtf8(Int64(N)*2)+' ELSE ID END';
    Verify(Predicate);
    RequireMemory(M.Storage.TrackChangesAndFlush,'Final idle');
    Verify(Predicate);
    ReportPeakRSS('FIXED_MEMORY');
    WriteLn('C5_FIXED_BENCH rows=',N,' fixed_dirty=',K,' churn=',Churn,
      ' seed_add_us=',SeedAddUs,' seed_flush_us=',SeedFlushUs,' seed_total_us=',SeedTotalUs,
      ' idle100_us=',IdleUs,' fixed_mutation_us=',FixedMutationUs,
      ' fixed_flush_us=',FixedFlushUs,' mixed_update_us=',MixedUpdateUs,
      ' mixed_add_us=',MixedAddUs,' mixed_delete_us=',MixedDeleteUs,
      ' mixed_flush_us=',MixedFlushUs,' mixed_total_us=',MixedTotalUs);
    WriteLn('C5_FIXED_ORACLE PASS');
    Flush(Output);
  finally
    R.Free;
    M.Free;
    Target.Free;
  end;
end;

{$ifdef LAB_RESTMEMORY_C5}
procedure TC5IndexTests.StableIDsAndDenseFallback;
var F: TRetryFixture; R: TOrmLabMemoryItem; I, P, Calls: Integer;
    Scan: Boolean; A: TID;
  procedure Change(ID: TID; Amount: Int64);
  begin
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R), 'Retrieve dirty ID');
    R.Amount := Amount;
    RequireMemory(F.Memory.Server.Orm.Update(R), 'Update dirty ID');
  end;
  procedure State(ExpectedPending: Integer; ExpectedScan: Boolean);
  begin
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan), 'Opt-in enabled');
    Check(P=ExpectedPending, 'Pending ID count');
    Check(Scan=ExpectedScan, 'Fallback state');
  end;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    R := TOrmLabMemoryItem.Create;
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    State(0,False);
    for I := 1 to 1024 do
      RequireMemory(F.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Seed ID');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,
      'Dense seed uses scan fallback');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush, 'Seed flush');
    State(0,False);
    Change(1000,7001);
    Change(1000,7002);
    Change(1000,7003);
    Change(5,8000);
    State(2,False);
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,5),'Delete dirty ID');
    RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,2),'Delete earlier slot');
    // Reuse an ID in a new resident object at the tail: stale ID is harmless.
    R.IDValue := 5;
    R.LabelText := 'replacement';
    R.Amount := 8001;
    RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=5,'Reinsert ID');
    A := F.Memory.Add('appended',9001);
    State(4,False);
    Calls := F.Orm.BatchCalls;
    Check(F.Memory.Storage.TrackChangesAndFlush,'Indexed mixed flush');
    Check(F.Orm.BatchCalls=Calls+1,'One batch');
    Check(Length(F.Orm.LastResults)=5,'Two deletes, two adds, one update');
    if Length(F.Orm.LastResults)=5 then
      Check((F.Orm.LastResults[0]=200) and (F.Orm.LastResults[1]=200) and
        (F.Orm.LastResults[2]=5) and (F.Orm.LastResults[3]=A) and
        (F.Orm.LastResults[4]=200),'Original slot ordering');
    Check(F.SqlCount=1024,'Exact cardinality');
    Check(F.SqlCount('ID=2')=0,'Earlier slot removed');
    Check(F.SqlCount('ID=5 AND LabelText=''replacement'' AND Amount=8001')=1,'Reused ID');
    Check(F.SqlCount('ID=1000 AND Amount=7003')=1,'Repeated update union');
    Check(F.SqlCount('ID='+Int64ToUtf8(A)+' AND LabelText=''appended'' AND Amount=9001')=1,'New row');
    State(0,False);
    Check(F.Memory.Storage.TrackChangesAndFlush,'Indexed idle');
    Check(F.Orm.BatchCalls=Calls+1,'No residual send');
    for I := 10 to 210 do Change(I,Int64(I)+10000);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,'Dense epoch falls back');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Dense fallback flush');
    Check(F.SqlCount('ID BETWEEN 10 AND 210 AND Amount=ID+10000')=201,'Dense values');
    State(0,False);
    Change(999,99999);
    State(1,False);
    Check(F.Memory.Storage.TrackChangesAndFlush,'Sparse epoch resumes');
    Check(F.SqlCount('ID=999 AND Amount=99999')=1,'Sparse value');
    State(0,False);
    Check(not F.Orm.DB.TransactionActive,'No open transaction');
  finally
    R.Free;
    F.Free;
  end;
end;

procedure TC5IndexTests.ConfigurationAndLegacyMasks;
var F: TRetryFixture; R: TOrmLabMemoryItem; ID: TID; P: Integer; Scan: Boolean;
    B: TFieldBits; Index: PtrInt; Resident: TOrmLabMemoryItem;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    R := TOrmLabMemoryItem.Create;
    F.Memory.Storage.TrackChangesUseDirtyIndex(False);
    ID := F.Memory.Add('legacy',1);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed');
    F.Memory.Storage.StorageLock(True);
    try
      Index := F.Memory.Storage.IDToIndex(ID);
      RequireMemory(Index>=0,'Resident');
      Resident := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
      Resident.Amount := 2;
      FillChar(B,SizeOf(B),0);
      PByte(@B)^ := 2;
      Resident.TrackedFields := B; // deliberately raw, permitted only in scan mode
    finally
      F.Memory.Storage.StorageUnlock;
    end;
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,
      'Enable on existing rows requires scan');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Existing raw dirty mask captured');
    Check(F.SqlCount('Amount=2')=1,'Legacy value');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and not Scan and (P=0),'New sparse epoch');
    F.Memory.Storage.TrackChanges(nil,nil);
    Check(not F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan),'Reconfiguration disables opt-in');
    F.Memory.Storage.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields,F.Target.Orm);
    Check(not F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan),'Legacy default retained');
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    F.Memory.Storage.DropValues(False);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,'Drop invalidates index');
    R.IDValue := ID;
    R.LabelText := 'legacy';
    R.Amount := 3;
    // DropValues does not enqueue destination deletes; test only index reset,
    // disable tracking before destruction instead of sending a duplicate insert.
    F.Memory.Storage.TrackChanges(nil,nil);
    Check(not F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan),'Reset disables index');
  finally R.Free; F.Free end;
end;

{$ifdef LAB_RESTMEMORY_C1}
procedure TC5IndexTests.CaptureFailureKeepsPending;
var F: TRetryFixture; P: Integer; Scan: Boolean; ID: TID; R: TOrmLabMemoryItem;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    ID := F.Memory.Add('retry',10);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed');
    R := TOrmLabMemoryItem.Create;
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R),'Retrieve');
    R.Amount := 11;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Update');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=1) and not Scan,'Sparse pending');
    F.Orm.RejectCapture := True;
    try
      Check(not F.Memory.Storage.TrackChangesAndFlush,'Capture rejected');
    finally F.Orm.RejectCapture := False end;
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=1) and not Scan,'Pending preserved');
    Check(F.SqlCount('Amount=10')=1,'No effect on failed capture');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Retry pending capture');
    Check(F.SqlCount('Amount=11')=1,'Exact effect');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=0) and not Scan,'Cleared after publication');
  finally R.Free; F.Free end;
end;

// Compare the actual immutable serialized snapshots, not only SQL end state.
// The destination rejects before SQL; replay is authorized only after that proof.
procedure TC5IndexTests.WireEquivalence;
var A, B: TRetryFixture; R: TOrmLabMemoryItem; I, P, Stage: Integer;
    Scan: Boolean; DA, DB: RawUtf8; GA, GB: Int64;
  procedure Change(F: TRetryFixture; ID: TID; Amount: Int64);
  begin
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R),'Wire retrieve');
    R.Amount := Amount;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Wire update');
  end;
  procedure Prepare(F: TRetryFixture; Epoch: Integer);
  var J: Integer;
  begin
    case Epoch of
      0: begin
        Change(F,220,9001);
        Change(F,220,9002);
        Change(F,5,8000);
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,5),'Wire delete 5');
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,2),'Wire delete 2');
        R.IDValue := 5; R.LabelText := 'replacement'; R.Amount := 8001;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=5,'Wire reuse 5');
        R.IDValue := 300; R.LabelText := 'forced'; R.Amount := 300;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=300,'Wire add 300');
        R.IDValue := 257; R.LabelText := 'out-of-order'; R.Amount := 257;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=257,'Wire add 257');
        Change(F,10,1010);
      end;
      1: for J := 20 to 99 do Change(F,J,10000+J);
      2: begin
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,300),'Wire delete 300');
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,257),'Wire delete 257');
      end;
    end;
  end;
begin
  A := nil; B := nil; R := nil;
  try
    A := TRetryFixture.Create; B := TRetryFixture.Create;
    R := TOrmLabMemoryItem.Create;
    A.Memory.Storage.TrackChangesUseDirtyIndex(False);
    B.Memory.Storage.TrackChangesUseDirtyIndex(True);
    for I := 1 to 256 do
    begin
      RequireMemory(A.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Wire seed scan');
      RequireMemory(B.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Wire seed index');
    end;
    RequireMemory(A.Memory.Storage.TrackChangesAndFlush,'Seed scan');
    RequireMemory(B.Memory.Storage.TrackChangesAndFlush,'Seed index');
    for Stage := 0 to 2 do
    begin
      Prepare(A,Stage); Prepare(B,Stage);
      Check(B.Memory.Storage.TrackChangesDirtyIndexState(P,Scan),'Wire index enabled');
      Check(Scan=(Stage=1),'Wire path selection');
      A.Orm.Reject := True; B.Orm.Reject := True;
      Check(not A.Memory.Storage.TrackChangesAndFlush,'Scan reject before SQL');
      Check(not B.Memory.Storage.TrackChangesAndFlush,'Index reject before SQL');
      RequireMemory(A.Memory.Storage.TrackChangesUnresolved(DA,GA),'Scan snapshot');
      RequireMemory(B.Memory.Storage.TrackChangesUnresolved(DB,GB),'Index snapshot');
      Check((DA<>'') and (DA=DB),'Exact serialized batch bytes and order');
      Check(A.Memory.Storage.TrackChangesResolve(GA,False),'Scan replay authorized');
      Check(B.Memory.Storage.TrackChangesResolve(GB,False),'Index replay authorized');
      A.Orm.Reject := False; B.Orm.Reject := False;
      Check(A.Memory.Storage.TrackChangesAndFlush,'Scan replay');
      Check(B.Memory.Storage.TrackChangesAndFlush,'Index replay');
      Check(A.SqlCount=B.SqlCount,'Same cardinality');
      Check(B.SqlCount('ID=220 AND Amount=9002')=1,'Repeated update');
      Check(B.SqlCount('ID=5 AND LabelText=''replacement'' AND Amount=8001')=1,'ID reuse');
      Check(B.SqlCount('ID=2')=0,'Deleted row');
      Check(B.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=0) and not Scan,'Epoch reset');
      WriteLn('C5_WIRE_MATCH epoch=',Stage,' bytes=',Length(DA));
    end;
    Check(A.SqlCount=255,'Final scan count');
    Check(B.SqlCount=255,'Final indexed count');
    Check(B.SqlCount('ID BETWEEN 20 AND 99 AND Amount=ID+10000')=80,'Dense exact values');
    Check(B.SqlCount('ID IN (257,300)')=0,'Delete-only values');
  finally R.Free; B.Free; A.Free end;
end;

{$else}
constructor TUpdiFlushWorker.Create(AStorage: TRestStorageInMemory);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FStorage := AStorage;
end;

procedure TUpdiFlushWorker.Execute;
begin
  try
    FlushOk := FStorage.TrackChangesAndFlush;
  except
    on E: Exception do Raised := True;
  end;
end;

procedure TC5IndexTests.ConcurrentEpoch;
var F: TRetryFixture; Worker: TUpdiFlushWorker;
    Entered, Release: TEvent; R: TOrmLabMemoryItem; P: Integer; Scan: Boolean;
begin
  F := TRetryFixture.Create;
  Worker := nil; Entered := nil; Release := nil; R := nil;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    RequireMemory(F.Memory.Add('first',1)=1,'Seed first');
    RequireMemory(F.Memory.Add('second',2)=2,'Seed second');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed flush');
    R := TOrmLabMemoryItem.Create;
    RequireMemory(F.Memory.Server.Orm.Retrieve(1,R),'Retrieve first');
    R.Amount := 11;
    RequireMemory(F.Memory.Server.Orm.Update(R),'First update');
    Entered := TEvent.Create(nil,True,False,'');
    Release := TEvent.Create(nil,True,False,'');
    F.Orm.EnteredSend := Entered;
    F.Orm.ReleaseSend := Release;
    Worker := TUpdiFlushWorker.Create(F.Memory.Storage);
    Worker.Start;
    RequireMemory(Entered.WaitFor(5000)=SyncObjs.wrSignaled,'Send barrier');
    RequireMemory(F.Memory.Server.Orm.Retrieve(2,R),'Retrieve second');
    R.Amount := 22;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Next-epoch update');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Concurrent flush is a no-op');
    Release.SetEvent;
    Worker.WaitFor;
    Check(Worker.FlushOk and not Worker.Raised and not F.Orm.BarrierTimedOut,
      'First send complete');
    F.Orm.EnteredSend := nil;
    F.Orm.ReleaseSend := nil;
    Check(F.SqlCount('ID=1 AND Amount=11')=1,'First effect');
    Check(F.SqlCount('ID=2 AND Amount=2')=1,'Second not captured prematurely');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and
      (P=1) and not Scan,'Next epoch retained');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Second flush');
    Check(F.SqlCount('ID=2 AND Amount=22')=1,'Second effect');
  finally
    if Release <> nil then Release.SetEvent;
    if Worker <> nil then begin Worker.WaitFor; Worker.Free end;
    F.Orm.EnteredSend := nil;
    F.Orm.ReleaseSend := nil;
    R.Free; Release.Free; Entered.Free; F.Free;
  end;
end;

{$ifdef RESTMEMORY_UPDI_FAULTS}
procedure TC5IndexTests.AllocationFallback;
var F: TRetryFixture; R: TOrmLabMemoryItem; P: Integer; Scan: Boolean;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    RequireMemory(F.Memory.Add('fault',1)=1,'Seed');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed flush');
    R := TOrmLabMemoryItem.Create;
    RequireMemory(F.Memory.Server.Orm.Retrieve(1,R),'Retrieve');
    F.Memory.Storage.TrackChangesInjectDirtyIndexFault(1);
    R.Amount := 2;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Registration OOM');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,
      'Registration fallback');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Registration fallback flush');
    Check(F.SqlCount('Amount=2')=1,'First exact value');
    R.Amount := 3;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Second update');
    F.Memory.Storage.TrackChangesInjectDirtyIndexFault(2);
    Check(F.Memory.Storage.TrackChangesAndFlush,'Resolution fallback flush');
    Check(F.SqlCount('Amount=3')=1,'Second exact value');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and
      (P=0) and not Scan,'Sparse epoch resumes');
  finally R.Free; F.Free end;
end;

procedure TC5IndexTests.ReenterWrite(Sender: TObject);
begin
  try
    FReenterStorage.EngineDelete(FReenterStorage.StoredClassProps.TableIndex,1);
  except
    on E: Exception do FReenterRejected := True;
  end;
end;

procedure TC5IndexTests.CaptureReentry;
var F: TRetryFixture; R: TOrmLabMemoryItem; P: Integer; Scan, Raised: Boolean;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    RequireMemory(F.Memory.Add('reentry',1)=1,'Seed');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed flush');
    R := TOrmLabMemoryItem.Create;
    RequireMemory(F.Memory.Server.Orm.Retrieve(1,R),'Retrieve');
    R.Amount := 2;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Update');
    FReenterStorage := F.Memory.Storage;
    FReenterRejected := False;
    Raised := False;
    F.Orm.OnCaptureUpdate := ReenterWrite;
    try
      try
        F.Memory.Storage.TrackChangesAndFlush;
      except
        on E: Exception do Raised := True;
      end;
    finally
      F.Orm.OnCaptureUpdate := nil;
      FReenterStorage := nil;
    end;
    Check(FReenterRejected and Raised,'Reentrant write rejected, capture aborted');
    Check(F.SqlCount('ID=1 AND Amount=1')=1,'Nothing transmitted');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and Scan,
      'Conservative next capture');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Remaining dirty row flush');
    Check(F.SqlCount('ID=1 AND Amount=2')=1,'Remaining dirty value');
  finally R.Free; F.Free end;
end;
{$endif}

procedure TC5IndexTests.BestEffortFailure;
var F: TRetryFixture; R: TOrmLabMemoryItem; ID: TID; Calls, P: Integer;
    Scan: Boolean;
begin
  F := TRetryFixture.Create;
  R := nil;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    ID := F.Memory.Add('best-effort',10);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed');
    R := TOrmLabMemoryItem.Create;
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R),'Retrieve');
    R.Amount := 11;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Update');
    F.Orm.DB.Execute('CREATE TRIGGER UpdiReject BEFORE UPDATE ON LabMemoryItem ' +
      'BEGIN SELECT RAISE(ABORT,''rejected''); END');
    TSynLog.Family.ExceptionIgnoreCurrentThread := true;
    try
      Check(not F.Memory.Storage.TrackChangesAndFlush,'Individual rejection exposed');
    finally
      TSynLog.Family.ExceptionIgnoreCurrentThread := false;
    end;
    Check(F.SqlCount('Amount=10')=1,'Rejected update not applied');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and
      (P=0) and not Scan,'Best-effort epoch consumed');
    F.Orm.DB.Execute('DROP TRIGGER UpdiReject');
    Calls := F.Orm.BatchCalls;
    Check(F.Memory.Storage.TrackChangesAndFlush,'Idle after error');
    Check(F.Orm.BatchCalls=Calls,'No automatic replay');
    R.Amount := 12;
    RequireMemory(F.Memory.Server.Orm.Update(R),'New update');
    Check(F.Memory.Storage.TrackChangesAndFlush,'New flush after failure');
    Check(F.SqlCount('Amount=12')=1,'New change persisted');
  finally
    R.Free;
    F.Free;
  end;
end;

procedure TC5IndexTests.DirectNotification;
const
  AmountFields: array[0..0] of PUtf8Char = ('Amount');
var F: TRetryFixture; R: TOrmLabMemoryItem; ID: TID; Index: PtrInt;
    P: Integer; Scan: Boolean;
begin
  F := TRetryFixture.Create;
  try
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    ID := F.Memory.Add('direct',10);
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Seed');
    F.Memory.Storage.StorageLock(True);
    try
      Index := F.Memory.Storage.IDToIndex(ID);
      RequireMemory(Index>=0,'Resident');
      R := TOrmLabMemoryItem(F.Memory.Storage.Items[Index]);
      R.Amount := 25;
      F.Memory.Storage.TrackChangeUpdated(R,AmountFields);
    finally
      F.Memory.Storage.StorageUnlock;
    end;
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and
      (P=1) and not Scan,'Direct notification registered');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Direct flush');
    Check(F.SqlCount('Amount=25')=1,'Direct value');
  finally
    F.Free;
  end;
end;

procedure TC5IndexTests.WireEquivalence;
var A, B: TRetryFixture; R: TOrmLabMemoryItem; I, P, Stage: Integer;
    Scan: Boolean;
  procedure Change(F: TRetryFixture; ID: TID; Amount: Int64);
  begin
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R),'Wire retrieve');
    R.Amount := Amount;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Wire update');
  end;
  procedure Prepare(F: TRetryFixture; Epoch: Integer);
  var J: Integer;
  begin
    case Epoch of
      0: begin
        Change(F,220,9001);
        Change(F,220,9002);
        Change(F,5,8000);
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,5),'Wire delete 5');
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,2),'Wire delete 2');
        R.IDValue := 5; R.LabelText := 'replacement'; R.Amount := 8001;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=5,'Wire reuse 5');
        R.IDValue := 300; R.LabelText := 'forced'; R.Amount := 300;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=300,'Wire add 300');
        R.IDValue := 257; R.LabelText := 'out-of-order'; R.Amount := 257;
        RequireMemory(F.Memory.Server.Orm.Add(R,True,True,True)=257,'Wire add 257');
        Change(F,10,1010);
      end;
      1: for J := 20 to 99 do Change(F,J,10000+J);
      2: begin
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,300),'Wire delete 300');
        RequireMemory(F.Memory.Server.Orm.Delete(TOrmLabMemoryItem,257),'Wire delete 257');
      end;
    end;
  end;
begin
  A := nil; B := nil; R := nil;
  try
    A := TRetryFixture.Create; B := TRetryFixture.Create;
    R := TOrmLabMemoryItem.Create;
    A.Memory.Storage.TrackChangesUseDirtyIndex(False);
    B.Memory.Storage.TrackChangesUseDirtyIndex(True);
    for I := 1 to 256 do
    begin
      RequireMemory(A.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Wire seed scan');
      RequireMemory(B.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Wire seed index');
    end;
    RequireMemory(A.Memory.Storage.TrackChangesAndFlush,'Seed scan');
    RequireMemory(B.Memory.Storage.TrackChangesAndFlush,'Seed index');
    A.Orm.SaveWire := True;
    B.Orm.SaveWire := True;
    for Stage := 0 to 2 do
    begin
      Prepare(A,Stage); Prepare(B,Stage);
      Check(B.Memory.Storage.TrackChangesDirtyIndexState(P,Scan),'Wire index enabled');
      Check(Scan=(Stage=1),'Wire path selection');
      Check(A.Memory.Storage.TrackChangesAndFlush,'Scan flush');
      Check(B.Memory.Storage.TrackChangesAndFlush,'Index flush');
      Check((A.Orm.LastWire<>'') and (A.Orm.LastWire=B.Orm.LastWire),
        'Exact serialized batch bytes and order');
      Check(A.SqlCount=B.SqlCount,'Same cardinality');
      Check(B.SqlCount('ID=220 AND Amount=9002')=1,'Repeated update');
      Check(B.SqlCount('ID=5 AND LabelText=''replacement'' AND Amount=8001')=1,'ID reuse');
      Check(B.SqlCount('ID=2')=0,'Deleted row');
      Check(B.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=0) and not Scan,'Epoch reset');
      WriteLn('C5_WIRE_MATCH epoch=',Stage,' bytes=',Length(A.Orm.LastWire));
    end;
    Check(A.SqlCount=255,'Final scan count');
    Check(B.SqlCount=255,'Final indexed count');
    Check(B.SqlCount('ID BETWEEN 20 AND 99 AND Amount=ID+10000')=80,'Dense exact values');
    Check(B.SqlCount('ID IN (257,300)')=0,'Delete-only values');
  finally R.Free; B.Free; A.Free end;
end;

{$endif}

procedure TC5CrossoverTests.DensityBoundary;
var F: TRetryFixture; R: TOrmLabMemoryItem; I, P: Integer; Scan: Boolean;
  procedure Change(ID: Integer);
  begin
    RequireMemory(F.Memory.Server.Orm.Retrieve(ID,R),'Boundary retrieve');
    R.Amount := 10000+ID;
    RequireMemory(F.Memory.Server.Orm.Update(R),'Boundary update');
  end;
begin
  F := TRetryFixture.Create; R := nil;
  try
    R := TOrmLabMemoryItem.Create;
    F.Memory.Storage.TrackChangesUseDirtyIndex(True);
    for I := 1 to 2000 do
      RequireMemory(F.Memory.Add('row-'+Int64ToUtf8(I),I)=I,'Boundary seed');
    RequireMemory(F.Memory.Storage.TrackChangesAndFlush,'Boundary seed flush');
    for I := 1 to 100 do Change(I);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=100) and not Scan,'5 percent inclusive indexed');
    Change(101);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=100) and Scan,'Next registration selects scan');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Boundary flush');
    Check(F.SqlCount('ID BETWEEN 1 AND 101 AND Amount=ID+10000')=101,'Boundary exact SQL');
    Check(F.SqlCount=2000,'Boundary cardinality');
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=0) and not Scan,'Boundary reset');
    Change(102);
    Check(F.Memory.Storage.TrackChangesDirtyIndexState(P,Scan) and (P=1) and not Scan,'Sparse resumes');
    Check(F.Memory.Storage.TrackChangesAndFlush,'Boundary sparse flush');
    Check(F.SqlCount('ID=102 AND Amount=10102')=1,'Boundary sparse value');
  finally R.Free; F.Free end;
end;

procedure TC5CrossoverSuite.Reproduction;
begin AddCase(TC5CrossoverTests) end;

procedure TC5IndexSuite.Reproduction;
begin AddCase(TC5IndexTests) end;
{$endif}

{$ifdef LAB_RESTMEMORY_C503}
{$I c5-hardening.inc}
{$endif}

var BenchRows, BenchOrder, RealSeed: Integer;
begin
  {$ifdef LAB_RESTMEMORY_C503}
  if (ParamCount=1) and (ParamStr(1)='c5-hardening') then
  begin
    RunNativeSuite(TC5HardeningSuite, 'Lab 53E - C5-03 correctness');
    Exit;
  end;
  {$endif}
  {$ifdef LAB_RESTMEMORY_C5}
  if (ParamCount=1) and (ParamStr(1)='c5-crossover') then
  begin
    RunNativeSuite(TC5CrossoverSuite, 'Lab 53E - C5 crossover boundary');
    Exit;
  end;
  if (ParamCount=1) and (ParamStr(1)='c5-index') then
  begin
    RunNativeSuite(TC5IndexSuite, 'Lab 53E - C5 opt-in dirty index');
    Exit;
  end;
  {$endif}
  if (ParamCount=2) and (ParamStr(1)='c5-fixed-mixed') then
  begin
    ExitCode := 2;
    if TryStrToInt(ParamStr(2),BenchRows) and
       ((BenchRows=10000) or (BenchRows=100000) or (BenchRows=1000000)) then
    try
      RunC5FixedMixedBenchmark(BenchRows);
      ExitCode := 0;
    except
      on E: Exception do
      begin
        WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message);
        ExitCode := 1;
      end;
    end;
    Exit;
  end;
  if (ParamCount=4) and (ParamStr(1)='realistic-bench') then
  begin
    ExitCode := 2;
    if TryStrToInt(ParamStr(2),BenchRows) and TryStrToInt(ParamStr(3),RealSeed) and
       TryStrToInt(ParamStr(4),BenchOrder) and
       ((BenchRows=10000) or (BenchRows=100000) or (BenchRows=1000000)) and
       (RealSeed>=1) and (RealSeed<=1000000) and (BenchOrder>=0) and (BenchOrder<=17) then
    try
      RunRealisticBenchmark(BenchRows,RealSeed,BenchOrder);
      ExitCode := 0;
    except
      on E: Exception do
      begin
        WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message);
        ExitCode := 1;
      end;
    end;
    Exit;
  end;
  BenchOrder := 0;
  if (ParamCount = 3) and not TryStrToInt(ParamStr(3), BenchOrder) then
    BenchOrder := -1;
  if ((ParamCount = 2) or (ParamCount = 3)) and
     ((ParamStr(1) = 'flush-bench') or (ParamStr(1) = 'flush-diagnose') or
      (ParamStr(1) = 'flush-observe')) and
     TryStrToInt(ParamStr(2), BenchRows) and
     (BenchOrder >= 0) and (BenchOrder <= 5) and
     ((BenchRows=1000) or (BenchRows=10000) or (BenchRows=100000)) then
  begin
    try
      RunFlushBenchmark(BenchRows, ParamStr(1) <> 'flush-bench',
        ParamStr(1) = 'flush-observe', BenchOrder);
      ExitCode := 0;
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message);
        ExitCode := 1;
      end;
    end;
  end
  else if (ParamCount = 1) and (ParamStr(1) = 'engine-mask') then
    RunNativeSuite(TEngineMaskSuite, 'Lab 53E - EngineUpdate JSON dirty mask')
  else if (ParamCount = 1) and (ParamStr(1) = 'mask-direct') then
    RunNativeSuite(TMaskDirectSuite, 'Lab 53E - direct dirty union and UpdateOne')
  else if (ParamCount = 1) and (ParamStr(1) = 'mask-diagnostic') then
    RunNativeSuite(TMaskDiagnosticSuite, 'Lab 53E - dirty mask diagnostics')
  else if ParamCount = 0 then RunNativeSuite(TLabSuite, 'Lab 53E - tracking control')
  else if (ParamCount = 1) and (ParamStr(1) = 'c3-edge') then
    RunNativeSuite(TC3EdgeSuite, 'Lab 53E - clean prefix and tail regression')
  else if (ParamCount = 1) and (ParamStr(1) = 'issue3') then
    RunNativeSuite(TIssueSuite, 'Lab 53E - issue 3 strict reproduction')
  else if (ParamCount = 1) and (ParamStr(1) = 'c1-blocked') then
    RunNativeSuite(TC1BlockedSuite, 'Lab 53E - fail closed unresolved batch')
  {$ifdef LAB_RESTMEMORY_C1}
  else if (ParamCount = 1) and (ParamStr(1) = 'c4-edge') then
    RunNativeSuite(TC4EdgeSuite, 'Lab 53E - C4 positions, ordering and lifecycle')
  else if (ParamCount = 1) and (ParamStr(1) = 'c1-concurrent') then
    RunNativeSuite(TC1ConcurrentSuite, 'Lab 53E - concurrent tracking and repeated rejection')
  else if (ParamCount = 1) and (ParamStr(1) = 'c1-capture') then
    RunNativeSuite(TC1CaptureSuite, 'Lab 53E - incomplete batch capture')
  else if (ParamCount = 1) and (ParamStr(1) = 'c1-resolve') then
    RunNativeSuite(TC1ResolutionSuite, 'Lab 53E - explicit verified resolution')
  {$endif}
  else if (ParamCount = 1) and (ParamStr(1) = 'retry-mixed') then
    RunNativeSuite(TRetryMixedSuite, 'Lab 53E - rejected mixed batch retry')
  else if (ParamCount = 1) and (ParamStr(1) = 'tracking-partial') then
    RunNativeSuite(TTrackingPartialSuite, 'Lab 53E - real tracking partial failure')
  else if (ParamCount = 1) and (ParamStr(1) = 'partial-batch') then
    RunNativeSuite(TPartialBatchSuite, 'Lab 53E - batch partial failure contract')
  else if (ParamCount = 1) and (ParamStr(1) = 'reply-lost') then
    RunNativeSuite(TLostReplySuite, 'Lab 53E - applied batch lost acknowledgement')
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
