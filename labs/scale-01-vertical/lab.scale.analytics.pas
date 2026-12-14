unit lab.scale.analytics;

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, mormot.core.base, mormot.core.threads,
  mormot.db.raw.sqlite3;

const
  CLICK_BATCH_MAX = 128;
  CLICK_BATCH_US = 5000;

type
  TClickEvent = record
    Seq, Occurred, AdmittedUs: Int64;
    Code: RawUtf8;
  end;
  TClickEvents = array of TClickEvent;
  TClickPop = (cpRow, cpTimeout, cpStopped);
  TClickWaitPolicy = (cwPoll, cwEvent);
  // Owned by one waiting call, borrowed by the gate-protected list.
  TClickWaitRegistration = class
  public
    Seq: Int64;
    Signal: TEvent;
    Next: TClickWaitRegistration;
    constructor Create(ASeq: Int64);
    destructor Destroy; override;
  end;
  TClickStats = record
    Accepted, Committed, Rejected, Unconfirmed, Batches: Int64;
    DurableSeq, WaitConfirmed, WaitFailed, WaitTimeout: Int64;
    WaitUs, WaitMaxUs, AppendUs, ApplyUs: Int64;
    AppendMaxUs, ApplyMaxUs: Int64;
    BatchMax, Waiting: Integer;
    Pending, Queued, Peak: Integer;
    Closed, Failed: Boolean;
  end;

  // Gate protects admission and accounting, including in-flight records.
  TClickBuffer = class
  private
    FGate: TCriticalSection;
    FReadable: TEvent;
    FWaitPolicy: TClickWaitPolicy;
    FWaiters: TClickWaitRegistration;
    FQueue: TSynQueue;
    FCapacity: Integer;
    FNextSeq: Int64;
    FStats: TClickStats;
    procedure UpdateEvent;
    procedure NotifyWaiters;
    procedure RemoveWaiter(Waiter: TClickWaitRegistration);
  public
    constructor Create(Capacity: Integer; WaitPolicy: TClickWaitPolicy = cwPoll);
    destructor Destroy; override;
    function Submit(const Code: RawUtf8; Occurred: Int64; out Seq: Int64): Boolean;
    function PopUntil(out Row: TClickEvent; DeadlineUs: Int64): TClickPop;
    procedure ConfirmDurable(Seq: Int64);
    function WaitDurable(Seq: Int64; TimeoutMs: Cardinal = 5000): Boolean;
    procedure Complete(Count: Integer; AppendUs: Int64 = 0; ApplyUs: Int64 = 0);
    procedure Close;
    procedure Fail;
    procedure Abandon;
    function Snapshot: TClickStats;
  end;

  // Exclusive SQLite owner after startup, until worker join.
  TClickStore = class
  private
    FDb: TSqlDataBase;
    FRunId: Int64;
    FDurable: Boolean;
  public
    constructor Create(const Path: string; Reopen: Boolean; Durable: Boolean = False);
    destructor Destroy; override;
    procedure CommitBatch(const Rows: TClickEvents; Count: Integer;
      InjectRollback: Boolean);
    procedure ReplayJournal;
    property RunId: Int64 read FRunId;
  end;

  TClickWorker = class(TThread)
  private
    FBuffer: TClickBuffer;
    FStore: TClickStore;
    FInjectRollback, FDurable, FInjectAfterJournal: Boolean;
    FPausePhase: Integer;
    procedure CrashWindow(Phase: Integer);
  protected
    procedure Execute; override;
  public
    constructor Create(Buffer: TClickBuffer; Store: TClickStore;
      InjectRollback, Durable, InjectAfterJournal: Boolean; PausePhase: Integer);
  end;

  TClickEngine = class
  private
    FStore: TClickStore;
    FBuffer: TClickBuffer;
    FWorker: TClickWorker;
    FRunId: Int64;
    FJoined, FDurable: Boolean;
  public
    constructor Create(const Path: string; Reopen: Boolean; Capacity: Integer;
      InjectRollback: Boolean = False; Durable: Boolean = False;
      InjectAfterJournal: Boolean = False; PausePhase: Integer = 0;
      WaitPolicy: TClickWaitPolicy = cwPoll);
    destructor Destroy; override;
    function Submit(const Code: RawUtf8; Occurred: Int64; out EventId: RawUtf8): Boolean;
    // Deferred adapter only: admission is not confirmation.
    function AdmitDeferred(const Code: RawUtf8; Occurred: Int64; out Seq: Int64): Boolean;
    function ConfirmDeferred(Seq: Int64; TimeoutMs: Cardinal; out EventId: RawUtf8): Boolean;
    function Ready: Boolean;
    function Stop: Boolean;
    function Snapshot: TClickStats;
    function Metrics: RawUtf8;
  end;

implementation

uses
  mormot.core.os, lab.scale.contracts;

const
  CLICK_APP_ID = 1396919346;
  CLICK_SCHEMA = 1;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then raise Exception.Create(Msg);
end;

constructor TClickWaitRegistration.Create(ASeq: Int64);
begin
  inherited Create;
  Seq := ASeq;
  Signal := TEvent.Create(nil, True, False, '');
end;

destructor TClickWaitRegistration.Destroy;
begin
  Signal.Free;
  inherited Destroy;
end;

constructor TClickBuffer.Create(Capacity: Integer; WaitPolicy: TClickWaitPolicy);
begin
  inherited Create;
  Require((Capacity >= 1) and (Capacity <= 65536), 'Invalid click capacity');
  FCapacity := Capacity;
  FWaitPolicy := WaitPolicy;
  FGate := TCriticalSection.Create;
  FReadable := TEvent.Create(nil, True, False, '');
  FQueue := TSynQueue.Create(TypeInfo(TClickEvents));
end;

destructor TClickBuffer.Destroy;
begin
  // Only after producers and consumer have joined. The list is borrowed.
  Assert(FWaiters = nil);
  FQueue.Free;
  FReadable.Free;
  FGate.Free;
  inherited Destroy;
end;

procedure TClickBuffer.UpdateEvent;
begin
  if FStats.Closed or FStats.Failed or (FStats.Queued > 0) then
    FReadable.SetEvent
  else
    FReadable.ResetEvent;
end;

procedure TClickBuffer.NotifyWaiters;
var
  W: TClickWaitRegistration;
begin
  // Caller owns FGate. Each event has exactly one waiter and is never reset.
  W := FWaiters;
  while W <> nil do
  begin
    if FStats.Failed or (W.Seq <= FStats.DurableSeq) then
      W.Signal.SetEvent;
    W := W.Next;
  end;
end;

procedure TClickBuffer.RemoveWaiter(Waiter: TClickWaitRegistration);
var
  W: TClickWaitRegistration;
begin
  // Caller owns FGate; unregister before the owner can destroy its event.
  if FWaiters = Waiter then
    FWaiters := Waiter.Next
  else
  begin
    W := FWaiters;
    while (W <> nil) and (W.Next <> Waiter) do W := W.Next;
    Require(W <> nil, 'Missing durable waiter');
    W.Next := Waiter.Next;
  end;
  Dec(FStats.Waiting);
end;

function TClickBuffer.Submit(const Code: RawUtf8; Occurred: Int64;
  out Seq: Int64): Boolean;
var
  Row: TClickEvent;
begin
  Seq := 0;
  FGate.Acquire;
  try
    if FStats.Closed or FStats.Failed or (FStats.Pending >= FCapacity) or
      not ValidCode(Code) or (Occurred < 0) then
    begin
      Inc(FStats.Rejected);
      Exit(False);
    end;
    try
      Require(FNextSeq < High(Int64), 'Click sequence exhausted');
      Row.Seq := FNextSeq + 1;
      Row.Occurred := Occurred;
      Row.Code := Code;
      QueryPerformanceMicroSeconds(Row.AdmittedUs);
      // TSynQueue uses RTTI ItemCopyFrom; no raw Move of managed values.
      FQueue.Push(Row);
      FNextSeq := Row.Seq;
      Inc(FStats.Accepted);
      Inc(FStats.Pending);
      Inc(FStats.Queued);
      if FStats.Pending > FStats.Peak then FStats.Peak := FStats.Pending;
      UpdateEvent;
      Seq := Row.Seq;
      Result := True;
    except
      // An exceptional Push may have modified the queue; stop using it.
      FStats.Failed := True;
      FStats.Closed := True;
      Inc(FStats.Rejected);
      UpdateEvent;
      NotifyWaiters;
      Result := False;
    end;
  finally FGate.Release end;
end;

function TClickBuffer.PopUntil(out Row: TClickEvent; DeadlineUs: Int64): TClickPop;
var
  NowUs, Remaining: Int64;
  WaitMs: Cardinal;
  W: TWaitResult;
begin
  Row := Default(TClickEvent);
  repeat
    FGate.Acquire;
    try
      if FStats.Failed then Exit(cpStopped);
      if FStats.Queued > 0 then
      begin
        Require(FQueue.Pop(Row), 'Click queue accounting mismatch');
        Dec(FStats.Queued);
        UpdateEvent;
        Exit(cpRow);
      end;
      if FStats.Closed then Exit(cpStopped);
      WaitMs := 100;
      if DeadlineUs <> 0 then
      begin
        QueryPerformanceMicroSeconds(NowUs);
        Remaining := DeadlineUs - NowUs;
        if Remaining <= 0 then Exit(cpTimeout);
        if Remaining < 100000 then WaitMs := Cardinal((Remaining + 999) div 1000);
      end;
    finally FGate.Release end;
    W := FReadable.WaitFor(WaitMs);
    Require((W = wrSignaled) or (W = wrTimeout), 'Click wait failed');
  until False;
end;

procedure TClickBuffer.ConfirmDurable(Seq: Int64);
begin
  FGate.Acquire;
  try
    Require((Seq > FStats.DurableSeq) and (Seq <= FNextSeq), 'Invalid durable watermark');
    FStats.DurableSeq := Seq;
    NotifyWaiters;
  finally FGate.Release end;
end;

function TClickBuffer.WaitDurable(Seq: Int64; TimeoutMs: Cardinal): Boolean;
var
  Started, Deadline, NowUs, Remaining: Int64;
  Waiter: TClickWaitRegistration;
  Registered: Boolean;
  W: TWaitResult;
  procedure RecordWait(var Counter: Int64);
  var
    Elapsed: Int64;
  begin
    QueryPerformanceMicroSeconds(Elapsed);
    Elapsed := Elapsed - Started;
    Inc(Counter);
    Inc(FStats.WaitUs, Elapsed);
    if Elapsed > FStats.WaitMaxUs then FStats.WaitMaxUs := Elapsed;
  end;
begin
  QueryPerformanceMicroSeconds(Started);
  Deadline := Started + Int64(TimeoutMs) * 1000;
  Waiter := nil;
  Registered := False;
  try
    if FWaitPolicy = cwEvent then
      Waiter := TClickWaitRegistration.Create(Seq);
    repeat
      FGate.Acquire;
      try
        Require((Seq > 0) and (Seq <= FNextSeq), 'Invalid wait sequence');
        // A confirmed append remains confirmed even if later apply fails.
        if Seq <= FStats.DurableSeq then
        begin
          RecordWait(FStats.WaitConfirmed);
          Exit(True);
        end;
        if FStats.Failed then
        begin
          RecordWait(FStats.WaitFailed);
          Exit(False);
        end;
        QueryPerformanceMicroSeconds(NowUs);
        Remaining := Deadline - NowUs;
        if Remaining <= 0 then
        begin
          RecordWait(FStats.WaitTimeout);
          Exit(False);
        end;
        // Atomic predicate check + publication under the same gate used by
        // ConfirmDurable/Fail. A notification before WaitFor is retained.
        if (Waiter <> nil) and not Registered then
        begin
          Waiter.Next := FWaiters;
          FWaiters := Waiter;
          Registered := True;
          Inc(FStats.Waiting);
        end;
      finally FGate.Release end;
      if Waiter = nil then
        Sleep(1)
      else
      begin
        W := Waiter.Signal.WaitFor(Cardinal((Remaining + 999) div 1000));
        if not (W in [wrSignaled, wrTimeout]) then
        begin
          // Do not authorize an ACK on a synchronization error.
          FGate.Acquire;
          try RecordWait(FStats.WaitFailed);
          finally FGate.Release end;
          Exit(False);
        end;
      end;
      // Recheck predicate after wake or timeout, never trust a signal alone.
    until False;
  finally
    if Registered then
    begin
      FGate.Acquire;
      try RemoveWaiter(Waiter);
      finally FGate.Release end;
    end;
    Waiter.Free;
  end;
end;

procedure TClickBuffer.Complete(Count: Integer; AppendUs, ApplyUs: Int64);
begin
  FGate.Acquire;
  try
    Require((Count > 0) and (Count <= FStats.Pending - FStats.Queued),
      'Invalid completed batch');
    Dec(FStats.Pending, Count);
    Inc(FStats.Committed, Count);
    Inc(FStats.Batches);
    Inc(FStats.AppendUs, AppendUs);
    Inc(FStats.ApplyUs, ApplyUs);
    if AppendUs > FStats.AppendMaxUs then FStats.AppendMaxUs := AppendUs;
    if ApplyUs > FStats.ApplyMaxUs then FStats.ApplyMaxUs := ApplyUs;
    if Count > FStats.BatchMax then FStats.BatchMax := Count;
  finally FGate.Release end;
end;

procedure TClickBuffer.Close;
begin
  FGate.Acquire;
  try
    FStats.Closed := True;
    UpdateEvent;
  finally FGate.Release end;
end;

procedure TClickBuffer.Fail;
begin
  FGate.Acquire;
  try
    FStats.Failed := True;
    FStats.Closed := True;
    UpdateEvent;
    NotifyWaiters;
  finally FGate.Release end;
end;

procedure TClickBuffer.Abandon;
begin
  // After the consumer ceases all DB work. Remaining managed queue values
  // are released by Destroy after join; unconfirmed is NOT proof of loss.
  FGate.Acquire;
  try
    if FStats.Pending <> 0 then
    begin
      FStats.Failed := True;
      Inc(FStats.Unconfirmed, FStats.Pending);
      FStats.Pending := 0;
      FStats.Queued := 0;
    end;
    FStats.Closed := True;
    UpdateEvent;
    NotifyWaiters;
  finally FGate.Release end;
end;

function TClickBuffer.Snapshot: TClickStats;
begin
  FGate.Acquire;
  try Result := FStats;
  finally FGate.Release end;
end;

constructor TClickStore.Create(const Path: string; Reopen, Durable: Boolean);
var
  AppId, Version, ExpectedVersion: Int64;
begin
  inherited Create;
  FDurable := Durable;
  ExpectedVersion := CLICK_SCHEMA + Ord(Durable);
  Require((Path <> '') and (Path <> '-') and (Path <> ':memory:') and
    DirectoryExists(ExtractFileDir(ExpandFileName(Path))) and
    not DirectoryExists(Path), 'Expected owned click fixture path');
  if Reopen then
    Require(FileExists(Path), 'Click fixture missing')
  else
    Require(not FileExists(Path) and not FileExists(Path + '-wal') and
      not FileExists(Path + '-shm') and not FileExists(Path + '-journal'),
      'Expected new click fixture');
  FDb := TSqlDataBase.Create(Path);
  if Reopen then
  begin
    FDb.Execute('PRAGMA application_id', AppId);
    FDb.Execute('PRAGMA user_version', Version);
    Require((AppId = CLICK_APP_ID) and (Version = ExpectedVersion), 'Not a click fixture');
  end;
  FDb.LockingMode := lmNormal;
  FDb.WALMode := True;
  FDb.Synchronous := smFull;
  FDb.UseCache := False;
  Require(FDb.WALMode and (FDb.Synchronous = smFull) and
    (FDb.LockingMode = lmNormal), 'Click SQLite settings mismatch');
  FDb.TransactionBegin;
  try
    if not Reopen then
    begin
      FDb.Execute('CREATE TABLE runs(run_id INTEGER PRIMARY KEY AUTOINCREMENT)');
      FDb.Execute('CREATE TABLE clicks(run_id INTEGER NOT NULL, seq INTEGER NOT NULL,' +
        'code TEXT NOT NULL, occurred INTEGER NOT NULL, PRIMARY KEY(run_id,seq)) WITHOUT ROWID');
      if FDurable then
        FDb.Execute('CREATE TABLE click_journal(run_id INTEGER NOT NULL, seq INTEGER NOT NULL,' +
          'code TEXT NOT NULL, occurred INTEGER NOT NULL, PRIMARY KEY(run_id,seq)) WITHOUT ROWID');
      FDb.Execute('PRAGMA application_id=' + RawUtf8(IntToStr(CLICK_APP_ID)));
      FDb.Execute('PRAGMA user_version=' + RawUtf8(IntToStr(ExpectedVersion)));
    end;
    // Reserve a fresh durable namespace before opening HTTP listeners.
    FDb.Execute('INSERT INTO runs DEFAULT VALUES');
    FDb.Execute('SELECT last_insert_rowid()', FRunId);
    Require(FRunId > 0, 'Invalid click run id');
    FDb.Commit;
  except
    if FDb.TransactionActive then FDb.RollBack;
    raise;
  end;
  if FDurable then ReplayJournal;
end;

destructor TClickStore.Destroy;
begin
  FDb.Free;
  inherited Destroy;
end;

procedure TClickStore.CommitBatch(const Rows: TClickEvents; Count: Integer;
  InjectRollback: Boolean);
var
  R: TSqlRequest;
  I: Integer;
begin
  Require((Count > 0) and (Count <= Length(Rows)) and
    not FDb.TransactionActive, 'Invalid click batch');
  FDb.TransactionBegin;
  try
    FDb.Lock;
    try
      try
        if FDurable then
          R.Prepare(FDb.DB, 'INSERT INTO click_journal(run_id,seq,code,occurred) VALUES(?,?,?,?)')
        else
          R.Prepare(FDb.DB, 'INSERT INTO clicks(run_id,seq,code,occurred) VALUES(?,?,?,?)');
        for I := 0 to Count - 1 do
        begin
          R.Bind(1, FRunId);
          R.Bind(2, Rows[I].Seq);
          R.Bind(3, Rows[I].Code);
          R.Bind(4, Rows[I].Occurred);
          Require(R.Step = SQLITE_DONE, 'Click insert failed');
          Require(R.Reset = SQLITE_OK, 'Click reset failed');
        end;
      finally R.Close end;
    finally FDb.UnLock end;
    if InjectRollback then raise Exception.Create('Injected click rollback');
    Require(FDb.TransactionActive, 'Click transaction ended prematurely');
    FDb.Commit;
    Require(not FDb.TransactionActive, 'Click commit incomplete');
  except
    if FDb.TransactionActive then FDb.RollBack;
    // Uncertain outcome: no blind retry.
    raise;
  end;
end;

procedure TClickStore.ReplayJournal;
var
  N: Int64;
begin
  Require(FDurable and not FDb.TransactionActive, 'Invalid journal replay');
  FDb.TransactionBegin;
  try
    // A replay of an already applied identity is allowed only with equal data.
    FDb.Execute('INSERT OR IGNORE INTO clicks(run_id,seq,code,occurred) ' +
      'SELECT run_id,seq,code,occurred FROM click_journal');
    FDb.Execute('SELECT count(*) FROM click_journal j LEFT JOIN clicks c ' +
      'ON c.run_id=j.run_id AND c.seq=j.seq WHERE c.run_id IS NULL ' +
      'OR c.code<>j.code OR c.occurred<>j.occurred', N);
    Require(N = 0, 'Journal identity/payload conflict');
    // Sink application and removal are atomic in the SAME local database.
    FDb.Execute('DELETE FROM click_journal');
    Require(FDb.TransactionActive, 'Replay transaction ended prematurely');
    FDb.Commit;
    Require(not FDb.TransactionActive, 'Replay commit incomplete');
  except
    if FDb.TransactionActive then FDb.RollBack;
    raise;
  end;
end;

constructor TClickWorker.Create(Buffer: TClickBuffer; Store: TClickStore;
  InjectRollback, Durable, InjectAfterJournal: Boolean; PausePhase: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FBuffer := Buffer;
  FStore := Store;
  FInjectRollback := InjectRollback;
  FDurable := Durable;
  FInjectAfterJournal := InjectAfterJournal;
  FPausePhase := PausePhase;
end;

procedure TClickWorker.CrashWindow(Phase: Integer);
begin
  if FPausePhase <> Phase then Exit;
  // Owned loopback fixture only: parent kills this process at a known boundary.
  WriteLn('DURABLE_WINDOW ', Phase);
  Flush(Output);
  Sleep(10000);
  raise Exception.Create('Crash window expired');
end;

procedure TClickWorker.Execute;
var
  Rows: TClickEvents;
  Row: TClickEvent;
  Count, I: Integer;
  Deadline, Started, Finished, AppendUs, ApplyUs: Int64;
  Pop: TClickPop;
begin
  try
    SetLength(Rows, CLICK_BATCH_MAX);
    repeat
      Pop := FBuffer.PopUntil(Row, 0);
      if Pop = cpStopped then Break;
      if Pop <> cpRow then Continue;
      Rows[0] := Row;
      Row := Default(TClickEvent);
      Count := 1;
      Deadline := Rows[0].AdmittedUs + CLICK_BATCH_US;
      while Count < CLICK_BATCH_MAX do
      begin
        Pop := FBuffer.PopUntil(Row, Deadline);
        if Pop <> cpRow then Break;
        Rows[Count] := Row;
        Row := Default(TClickEvent);
        Inc(Count);
      end;
      // No queue/admission lock during SQLite operations.
      QueryPerformanceMicroSeconds(Started);
      FStore.CommitBatch(Rows, Count, FInjectRollback);
      QueryPerformanceMicroSeconds(Finished);
      AppendUs := Finished - Started;
      ApplyUs := 0;
      if FDurable then
      begin
        // Commit returned, but ACK has not yet been authorized.
        if FInjectAfterJournal then
          raise Exception.Create('Injected failure after journal commit');
        CrashWindow(1);
        FBuffer.ConfirmDurable(Rows[Count - 1].Seq);
        CrashWindow(2);
        QueryPerformanceMicroSeconds(Started);
        FStore.ReplayJournal;
        QueryPerformanceMicroSeconds(Finished);
        ApplyUs := Finished - Started;
      end;
      // Retain admission capacity until application/removal commits.
      FBuffer.Complete(Count, AppendUs, ApplyUs);
      for I := 0 to Count - 1 do Rows[I] := Default(TClickEvent);
    until False;
  except
    FBuffer.Fail;
  end;
  FBuffer.Abandon;
end;

constructor TClickEngine.Create(const Path: string; Reopen: Boolean;
  Capacity: Integer; InjectRollback, Durable, InjectAfterJournal: Boolean;
  PausePhase: Integer; WaitPolicy: TClickWaitPolicy);
begin
  inherited Create;
  FDurable := Durable;
  FBuffer := TClickBuffer.Create(Capacity, WaitPolicy);
  FStore := TClickStore.Create(Path, Reopen, Durable);
  FRunId := FStore.RunId;
  FWorker := TClickWorker.Create(FBuffer, FStore, InjectRollback, Durable,
    InjectAfterJournal, PausePhase);
  FWorker.Start;
end;

destructor TClickEngine.Destroy;
begin
  if FWorker <> nil then Stop;
  FWorker.Free;
  FStore.Free;
  FBuffer.Free;
  inherited Destroy;
end;

function TClickEngine.Submit(const Code: RawUtf8; Occurred: Int64;
  out EventId: RawUtf8): Boolean;
var
  Seq: Int64;
begin
  EventId := '';
  Result := FBuffer.Submit(Code, Occurred, Seq);
  if Result and FDurable then Result := FBuffer.WaitDurable(Seq);
  if Result then EventId := RawUtf8(IntToStr(FRunId) + ':' + IntToStr(Seq));
end;

function TClickEngine.AdmitDeferred(const Code: RawUtf8; Occurred: Int64;
  out Seq: Int64): Boolean;
begin
  Require(FDurable, 'Deferred admission requires durable mode');
  Result := FBuffer.Submit(Code, Occurred, Seq);
end;

function TClickEngine.ConfirmDeferred(Seq: Int64; TimeoutMs: Cardinal;
  out EventId: RawUtf8): Boolean;
begin
  Require(FDurable, 'Deferred confirmation requires durable mode');
  EventId := '';
  Result := FBuffer.WaitDurable(Seq, TimeoutMs);
  if Result then EventId := RawUtf8(IntToStr(FRunId) + ':' + IntToStr(Seq));
end;

function TClickEngine.Ready: Boolean;
var
  S: TClickStats;
begin
  S := Snapshot;
  Result := not S.Failed and not S.Closed;
end;

function TClickEngine.Stop: Boolean;
var
  S: TClickStats;
begin
  if not FJoined then
  begin
    FBuffer.Close;
    FWorker.WaitFor;
    FJoined := True;
  end;
  S := Snapshot;
  Result := not S.Failed and (S.Pending = 0) and
    (S.Unconfirmed = 0) and (S.Accepted = S.Committed);
end;

function TClickEngine.Snapshot: TClickStats;
begin
  Result := FBuffer.Snapshot;
end;

function TClickEngine.Metrics: RawUtf8;
var
  S: TClickStats;
begin
  S := Snapshot;
  Result := RawUtf8('click_run ' + IntToStr(FRunId) + #10 +
    'click_accepted ' + IntToStr(S.Accepted) + #10 +
    'click_committed ' + IntToStr(S.Committed) + #10 +
    'click_rejected ' + IntToStr(S.Rejected) + #10 +
    'click_unconfirmed ' + IntToStr(S.Unconfirmed) + #10 +
    'click_pending ' + IntToStr(S.Pending) + #10 +
    'click_queued ' + IntToStr(S.Queued) + #10 +
    'click_peak ' + IntToStr(S.Peak) + #10 +
    'click_batches ' + IntToStr(S.Batches) + #10 +
    'click_durable_seq ' + IntToStr(S.DurableSeq) + #10 +
    'click_waiting ' + IntToStr(S.Waiting) + #10 +
    'click_wait_confirmed ' + IntToStr(S.WaitConfirmed) + #10 +
    'click_wait_failed ' + IntToStr(S.WaitFailed) + #10 +
    'click_wait_timeout ' + IntToStr(S.WaitTimeout) + #10 +
    'click_wait_us ' + IntToStr(S.WaitUs) + #10 +
    'click_wait_max_us ' + IntToStr(S.WaitMaxUs) + #10 +
    'click_append_us ' + IntToStr(S.AppendUs) + #10 +
    'click_append_max_us ' + IntToStr(S.AppendMaxUs) + #10 +
    'click_apply_us ' + IntToStr(S.ApplyUs) + #10 +
    'click_apply_max_us ' + IntToStr(S.ApplyMaxUs) + #10 +
    'click_batch_max ' + IntToStr(S.BatchMax) + #10 +
    'click_failed ' + IntToStr(Ord(S.Failed)) + #10);
end;

end.
