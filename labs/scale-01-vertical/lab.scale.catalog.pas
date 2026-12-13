unit lab.scale.catalog;

{$mode delphi}{$H+}

interface

uses
  SysUtils, mormot.core.base, mormot.core.os, mormot.core.collections,
  mormot.db.raw.sqlite3, lab.scale.contracts;

type
  TScaleLockPolicy = (slCritical, slReadWrite);

  // Owner of the whole read model. Call only while holding the catalog gate.
  // Never return borrowed pointers into the dictionary or backing array.
  TScaleIndex = class
  private
    FSlots: IKeyValue<RawUtf8, Integer>;
    FRows: array of TLinkValue;
    FCount: Integer;
  public
    constructor Create(Capacity: Integer);
    destructor Destroy; override;
    function Find(const Code: RawUtf8; out Value: TLinkValue): Boolean;
    procedure Put(const Code: RawUtf8; const Value: TLinkValue);
    property Count: Integer read FCount;
  end;

  // Critical is the qualified control. ReadWrite separates the serialized
  // writer/SQLite gate from short resident publication and lookup locks.
  // Lock order: writer FGate -> FRw; readers never acquire FGate.
  TScaleCatalog = class
  private
    FGate: TRTLCriticalSection;
    FGateInitialized: Boolean;
    FPolicy: TScaleLockPolicy;
    FRw: TRWLightLock;
    FFault: Cardinal; // monotonic atomic failure latch, candidate only
    FInjectAfterCommit: Boolean; // native-test fixture only; no CLI switch
    FMode: TScaleMode;
    FIndex: TScaleIndex;
    FDb: TSqlDataBase;
    FCount: Integer;
    FReady: Boolean;
    FHits, FMisses, FUpdates: Int64;
    procedure OpenFixture(const Path: string; Count: Integer; Reopen: Boolean);
    procedure BuildIndex(Count: Integer);
    function ReadSql(const Code: RawUtf8; out Value: TLinkValue): Boolean;
    procedure WriteSql(const Code: RawUtf8; const Value: TLinkValue);
    function ReadLocked(const Code: RawUtf8; out Value: TLinkValue): Boolean;
    function ResolveLocked(const Code: RawUtf8; NowSeconds: Int64;
      out Target: RawUtf8): TLinkOutcome;
    function CandidateReady: Boolean;
    function MutateConcurrent(const Code: RawUtf8;
      const Value: TLinkValue): TLinkOutcome;
    procedure Publish(const Code: RawUtf8; const Value: TLinkValue; Exists: Boolean);
  public
    constructor Create(Mode: TScaleMode; Count: Integer; const Path: string;
      Reopen: Boolean; Policy: TScaleLockPolicy = slCritical;
      InjectAfterCommit: Boolean = False);
    destructor Destroy; override;
    function Ready: Boolean;
    function Resolve(const Code: RawUtf8; NowSeconds: Int64;
      out Target: RawUtf8): TLinkOutcome;
    function Mutate(const Code: RawUtf8; const Value: TLinkValue): TLinkOutcome;
    function Metrics: RawUtf8;
    procedure ReportStorage;
  end;

implementation

const
  // SQLite application id and schema version distinguish owned lab fixtures.
  SCALE_APP_ID = 1396919345;
  SCALE_SCHEMA = 1;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then raise Exception.Create(Msg);
end;

constructor TScaleIndex.Create(Capacity: Integer);
begin
  inherited Create;
  Require((Capacity >= 1) and (Capacity <= SCALE_MAX_LINKS), 'Invalid capacity');
  FSlots := Collections.NewKeyValue<RawUtf8, Integer>;
  FSlots.Capacity := Capacity;
  SetLength(FRows, Capacity);
end;

destructor TScaleIndex.Destroy;
begin
  FSlots := nil;
  SetLength(FRows, 0);
  inherited Destroy;
end;

function TScaleIndex.Find(const Code: RawUtf8; out Value: TLinkValue): Boolean;
var
  Slot: Integer;
begin
  Value := Default(TLinkValue);
  Result := FSlots.TryGetValue(Code, Slot);
  if Result then
  begin
    Require((Slot >= 0) and (Slot < FCount), 'Invalid resident slot');
    Value := FRows[Slot]; // managed copy while the caller owns the lock
  end;
end;

procedure TScaleIndex.Put(const Code: RawUtf8; const Value: TLinkValue);
var
  Slot, Capacity: Integer;
begin
  Require(ValidCode(Code) and ValidLink(Value), 'Invalid link');
  if FSlots.TryGetValue(Code, Slot) then
  begin
    Require((Slot >= 0) and (Slot < FCount), 'Invalid resident slot');
    FRows[Slot] := Value;
    Exit;
  end;
  Require(FCount < SCALE_MAX_LINKS, 'Resident capacity exhausted');
  if FCount = Length(FRows) then
  begin
    Capacity := Length(FRows) * 2;
    if Capacity > SCALE_MAX_LINKS then Capacity := SCALE_MAX_LINKS;
    SetLength(FRows, Capacity);
  end;
  FSlots.Add(Code, FCount);
  FRows[FCount] := Value;
  Inc(FCount);
end;

constructor TScaleCatalog.Create(Mode: TScaleMode; Count: Integer;
  const Path: string; Reopen: Boolean; Policy: TScaleLockPolicy;
  InjectAfterCommit: Boolean);
begin
  inherited Create;
  Require((Policy = slCritical) or (Mode <> scSqlite),
    'ReadWrite policy requires a resident index');
  FPolicy := Policy;
  FInjectAfterCommit := InjectAfterCommit;
  FRw.Init;
  InitCriticalSection(FGate);
  FGateInitialized := True;
  Require((Count >= 1) and (Count <= SCALE_MAX_LINKS), 'Invalid fixture count');
  FMode := Mode;
  if Mode = scMemory then
  begin
    Require((Path = '-') and not Reopen, 'Memory mode has no database');
    FCount := Count;
  end
  else
    OpenFixture(Path, Count, Reopen);
  if Mode <> scSqlite then BuildIndex(FCount);
  FReady := True; // all state is constructed before listeners start
end;

destructor TScaleCatalog.Destroy;
begin
  // Composition root must stop and join every HTTP listener first.
  FIndex.Free;
  FDb.Free;
  FRw.Done;
  if FGateInitialized then DoneCriticalSection(FGate);
  inherited Destroy;
end;

procedure TScaleCatalog.OpenFixture(const Path: string; Count: Integer;
  Reopen: Boolean);
var
  N, AppId, Version: Int64;
begin
  Require((Path <> '') and (Path <> '-') and (Path <> ':memory:') and
    DirectoryExists(ExtractFileDir(ExpandFileName(Path))) and
    not DirectoryExists(Path), 'Expected owned fixture path');
  if Reopen then
    Require(FileExists(Path), 'Fixture missing')
  else
    Require(not FileExists(Path) and not FileExists(Path + '-wal') and
      not FileExists(Path + '-shm') and not FileExists(Path + '-journal'),
      'Expected new fixture');
  FDb := TSqlDataBase.Create(Path);
  if Reopen then
  begin
    FDb.Execute('PRAGMA application_id', AppId);
    FDb.Execute('PRAGMA user_version', Version);
    Require((AppId = SCALE_APP_ID) and (Version = SCALE_SCHEMA),
      'Not a SCALE-01 fixture');
  end;
  FDb.LockingMode := lmNormal;
  FDb.WALMode := True;
  FDb.Synchronous := smFull;
  FDb.UseCache := False;
  Require(FDb.WALMode and (FDb.Synchronous = smFull) and
    (FDb.LockingMode = lmNormal), 'SQLite settings mismatch');
  if not Reopen then
  begin
    FDb.TransactionBegin;
    try
      FDb.Execute('CREATE TABLE links(code TEXT PRIMARY KEY NOT NULL, ' +
        'target TEXT NOT NULL, expires INTEGER NOT NULL CHECK(expires>=0), ' +
        'active INTEGER NOT NULL CHECK(active IN (0,1))) WITHOUT ROWID');
      FDb.Execute('WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 ' +
        'FROM n WHERE i<' + RawUtf8(IntToStr(Count)) +
        ') INSERT INTO links SELECT ''l''||i,''https://example.invalid/v1/''||i,0,1 FROM n');
      FDb.Execute('PRAGMA application_id=' + RawUtf8(IntToStr(SCALE_APP_ID)));
      FDb.Execute('PRAGMA user_version=' + RawUtf8(IntToStr(SCALE_SCHEMA)));
      FDb.Commit;
    except
      if FDb.TransactionActive then FDb.RollBack;
      raise;
    end;
  end;
  FDb.Execute('SELECT count(*) FROM links', N);
  Require((N > 0) and (N <= SCALE_MAX_LINKS), 'Invalid stored count');
  if not Reopen then Require(N = Count, 'Seed count mismatch');
  FCount := Integer(N);
end;

procedure TScaleCatalog.BuildIndex(Count: Integer);
var
  I, Step: Integer;
  R: TSqlRequest;
  Code: RawUtf8;
  V: TLinkValue;
begin
  FIndex := TScaleIndex.Create(Count);
  if FDb = nil then
  begin
    for I := 1 to Count do FIndex.Put(FixtureCode(I), FixtureValue(I));
    Exit;
  end;
  FDb.Lock;
  try
    try
      R.Prepare(FDb.DB, 'SELECT code,target,expires,active FROM links');
      Step := R.Step;
      while Step = SQLITE_ROW do
      begin
        R.FieldUtf8(0, Code);
        R.FieldUtf8(1, V.Target);
        V.Expires := R.FieldInt(2);
        V.Active := R.FieldInt(3) = 1;
        FIndex.Put(Code, V);
        Step := R.Step;
      end;
      Require(Step = SQLITE_DONE, 'Incomplete rebuild');
    finally R.Close end;
  finally FDb.UnLock end;
  Require(FIndex.Count = Count, 'Rebuild count mismatch');
end;

function TScaleCatalog.ReadSql(const Code: RawUtf8;
  out Value: TLinkValue): Boolean;
var
  R: TSqlRequest;
  Step: Integer;
begin
  Value := Default(TLinkValue);
  FDb.Lock;
  try
    try
      R.Prepare(FDb.DB, 'SELECT target,expires,active FROM links WHERE code=?');
      R.Bind(1, Code);
      Step := R.Step;
      Result := Step = SQLITE_ROW;
      if Result then
      begin
        R.FieldUtf8(0, Value.Target);
        Value.Expires := R.FieldInt(1);
        Value.Active := R.FieldInt(2) = 1;
        Require(ValidLink(Value), 'Invalid stored link');
        Require(R.Step = SQLITE_DONE, 'Duplicate key');
      end
      else Require(Step = SQLITE_DONE, 'Read failed');
    finally R.Close end;
  finally FDb.UnLock end;
end;

procedure TScaleCatalog.WriteSql(const Code: RawUtf8; const Value: TLinkValue);
var
  R: TSqlRequest;
begin
  // An autocommit statement in WAL/FULL. No batching in this first increment.
  FDb.LockAndFlushCache;
  try
    try
      R.Prepare(FDb.DB, 'INSERT INTO links(code,target,expires,active) VALUES(?,?,?,?) ' +
        'ON CONFLICT(code) DO UPDATE SET target=excluded.target,' +
        'expires=excluded.expires,active=excluded.active');
      R.Bind(1, Code);
      R.Bind(2, Value.Target);
      R.Bind(3, Value.Expires);
      R.Bind(4, Int64(Ord(Value.Active)));
      Require(R.Step = SQLITE_DONE, 'Mutation failed');
    finally R.Close end;
  finally FDb.UnLock end;
end;

function TScaleCatalog.ReadLocked(const Code: RawUtf8;
  out Value: TLinkValue): Boolean;
begin
  if FIndex <> nil then Result := FIndex.Find(Code, Value)
  else Result := ReadSql(Code, Value);
end;

function TScaleCatalog.CandidateReady: Boolean;
begin
  // FReady is initialized before listeners and never changed in RW mode.
  Result := FReady and not LockedHas32(FFault, 1);
end;

function TScaleCatalog.Ready: Boolean;
begin
  if FPolicy = slReadWrite then Exit(CandidateReady);
  EnterCriticalSection(FGate);
  try Result := FReady;
  finally LeaveCriticalSection(FGate) end;
end;

function TScaleCatalog.ResolveLocked(const Code: RawUtf8; NowSeconds: Int64;
  out Target: RawUtf8): TLinkOutcome;
var
  V: TLinkValue;
begin
  if not ReadLocked(Code, V) or not V.Active or
    ((V.Expires <> 0) and (V.Expires <= NowSeconds)) then
  begin
    if FPolicy = slReadWrite then LockedInc64(@FMisses)
    else Inc(FMisses);
    Exit(loMissing);
  end;
  Target := V.Target;
  if FPolicy = slReadWrite then LockedInc64(@FHits)
  else Inc(FHits);
  Result := loFound;
end;

function TScaleCatalog.Resolve(const Code: RawUtf8; NowSeconds: Int64;
  out Target: RawUtf8): TLinkOutcome;
begin
  Target := '';
  if not ValidCode(Code) then Exit(loInvalid);
  if FPolicy = slReadWrite then
  begin
    FRw.ReadLock;
    try
      if not CandidateReady then Exit(loUnavailable);
      try
        Result := ResolveLocked(Code, NowSeconds, Target);
      except
        // Never upgrade a read lock. Latch failure before releasing it.
        LockedSet32(FFault, 1, 0);
        Target := '';
        Result := loUnavailable;
      end;
    finally FRw.ReadUnLock end;
    Exit;
  end;
  EnterCriticalSection(FGate);
  try
    if not FReady then Exit(loUnavailable);
    try
      Result := ResolveLocked(Code, NowSeconds, Target);
    except
      FReady := False;
      Target := '';
      Result := loUnavailable;
    end;
  finally LeaveCriticalSection(FGate) end;
end;

procedure TScaleCatalog.Publish(const Code: RawUtf8; const Value: TLinkValue;
  Exists: Boolean);
begin
  // Native fault-injection fixture; never set from a network request.
  if FInjectAfterCommit then
    raise Exception.Create('Injected failure after commit before publication');
  if FIndex <> nil then FIndex.Put(Code, Value);
  if not Exists then Inc(FCount);
  Inc(FUpdates);
end;

function TScaleCatalog.MutateConcurrent(const Code: RawUtf8;
  const Value: TLinkValue): TLinkOutcome;
var
  Old: TLinkValue;
  Exists: Boolean;
begin
  EnterCriticalSection(FGate);
  try
    if not CandidateReady then Exit(loUnavailable);
    if FDb = nil then Exit(loReadOnly);
    try
      // Only this writer can change the catalog; use a read lock for lookup.
      FRw.ReadLock;
      try
        Exists := FIndex.Find(Code, Old);
        if not Exists and (FCount >= SCALE_MAX_LINKS) then Exit(loCapacity);
      finally FRw.ReadUnLock end;
      // Do not hold a spinning RW lock across disk I/O. Reads overlapping
      // this unacknowledged mutation may see the previous published value.
      WriteSql(Code, Value);
      FRw.WriteLock;
      try
        if not CandidateReady then Exit(loUnavailable);
        try
          Publish(Code, Value, Exists);
          Result := loUpdated;
        except
          // Publication may have partially changed the index. Latch before
          // releasing the exclusive lock so no new reader sees partial data.
          LockedSet32(FFault, 1, 0);
          Result := loUnavailable;
        end;
      finally FRw.WriteUnLock end;
    except
      LockedSet32(FFault, 1, 0);
      Result := loUnavailable;
    end;
  finally LeaveCriticalSection(FGate) end;
end;

function TScaleCatalog.Mutate(const Code: RawUtf8;
  const Value: TLinkValue): TLinkOutcome;
var
  Old: TLinkValue;
  Exists: Boolean;
begin
  if not ValidCode(Code) or not ValidLink(Value) then Exit(loInvalid);
  if FPolicy = slReadWrite then Exit(MutateConcurrent(Code, Value));
  EnterCriticalSection(FGate);
  try
    if not FReady then Exit(loUnavailable);
    if FDb = nil then Exit(loReadOnly);
    try
      Exists := ReadLocked(Code, Old);
      if not Exists and (FCount >= SCALE_MAX_LINKS) then Exit(loCapacity);
      WriteSql(Code, Value);
      Publish(Code, Value, Exists);
      Result := loUpdated;
    except
      FReady := False;
      Result := loUnavailable;
    end;
  finally LeaveCriticalSection(FGate) end;
end;

function TScaleCatalog.Metrics: RawUtf8;
var
  IsReady: Boolean;
  Count: Integer;
  Hits, Misses, Updates: Int64;
begin
  if FPolicy = slReadWrite then
  begin
    // Exclusive only for copying counters; formatting outside the lock.
    FRw.WriteLock;
    try
      IsReady := CandidateReady;
      Count := FCount;
      Hits := FHits;
      Misses := FMisses;
      Updates := FUpdates;
    finally FRw.WriteUnLock end;
  end
  else
  begin
    EnterCriticalSection(FGate);
    try
      IsReady := FReady;
      Count := FCount;
      Hits := FHits;
      Misses := FMisses;
      Updates := FUpdates;
    finally LeaveCriticalSection(FGate) end;
  end;
  Result := RawUtf8('ready ' + IntToStr(Ord(IsReady)) + #10 +
    'links ' + IntToStr(Count) + #10 +
    'resolved ' + IntToStr(Hits) + #10 +
    'missed ' + IntToStr(Misses) + #10 +
    'mutations ' + IntToStr(Updates) + #10);
end;

procedure TScaleCatalog.ReportStorage;
var
  V: RawUtf8;
begin
  // Called before listener creation only.
  if FDb = nil then
    WriteLn('SQLITE_VERSION N/A')
  else
  begin
    FDb.Execute('SELECT sqlite_version()', V);
    WriteLn('SQLITE_VERSION ', V);
    FDb.Execute('SELECT sqlite_source_id()', V);
    WriteLn('SQLITE_SOURCE_ID ', V);
  end;
end;

end.
