program LabScale01;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils, Classes, mormot.core.base, mormot.core.test,
  mormot.net.http, mormot.net.server, mormot.net.async,
  mormot.db.raw.sqlite3, mormot.db.raw.sqlite3.static, lab.native.runner, lab.temp.db,
  lab.scale.contracts, lab.scale.catalog, lab.scale.http, lab.scale.analytics,
  lab.scale.deferred;

type
  TScaleTests = class(TSynTestCase)
  published
    procedure Validation;
    procedure ResidentIndex;
    procedure CatalogParityAndRestart;
    procedure ConcurrentPublication;
    procedure ReadWritePublication;
    procedure FailedPublication;
    procedure ClickBufferOwnership;
    procedure ClickDrainAndRollback;
    procedure DurableJournalRecovery;
    procedure DurableWaitNotifications;
  end;

  TScaleSuite = class(TSynTests)
  published
    procedure Scale;
  end;

  TReadProbe = class(TThread)
  private
    FCatalog: TScaleCatalog;
    FFailed: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Catalog: TScaleCatalog);
    property Failed: Boolean read FFailed;
  end;

type
  TDurableWaitProbe = class(TThread)
  private
    FBuffer: TClickBuffer;
    FSeq: Int64;
    FConfirmed, FError: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Buffer: TClickBuffer; Seq: Int64);
    property Confirmed: Boolean read FConfirmed;
    property Error: Boolean read FError;
  end;

constructor TDurableWaitProbe.Create(Buffer: TClickBuffer; Seq: Int64);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FBuffer := Buffer;
  FSeq := Seq;
end;

procedure TDurableWaitProbe.Execute;
begin
  try
    FConfirmed := FBuffer.WaitDurable(FSeq);
  except
    FError := True;
  end;
end;

constructor TReadProbe.Create(Catalog: TScaleCatalog);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FCatalog := Catalog;
end;

procedure TReadProbe.Execute;
var
  I: Integer;
  Target: RawUtf8;
begin
  try
    for I := 1 to 2000 do
      if (FCatalog.Resolve('l1', 1, Target) <> loFound) or
        ((Target <> 'https://example.invalid/v1/1') and
         (Target <> 'https://example.invalid/changed')) then
      begin
        FFailed := True;
        Exit;
      end;
  except
    FFailed := True;
  end;
end;

procedure TScaleTests.Validation;
var
  Code: RawUtf8;
  V: TLinkValue;
begin
  Check(ValidCode('l1'));
  Check(not ValidCode(''));
  Check(not ValidCode('a/b'));
  Check(not ValidCode('ABC'));
  Check(ParseMutation('l1'#9'https://example.invalid/new'#9'10'#9'1', Code, V));
  Check((Code = 'l1') and (V.Expires = 10) and V.Active);
  Check(not ParseMutation('l1'#9'https://example.invalid/a'#13#10'b'#9'0'#9'1', Code, V));
  Check(not ParseMutation('l1'#9'https://other.invalid/a'#9'0'#9'1', Code, V));
  Check(not ParseMutation('l1'#9'https://example.invalid/a'#9'-1'#9'1', Code, V));
  Check(not ParseMutation('l1'#9'https://example.invalid/a'#9'0'#9'1'#9'1', Code, V));
end;

procedure TScaleTests.ResidentIndex;
var
  Index: TScaleIndex;
  V, Old: TLinkValue;
begin
  Index := TScaleIndex.Create(1);
  try
    Index.Put('l1', FixtureValue(1));
    Index.Put('l2', FixtureValue(2));
    Check(Index.Count = 2);
    Check(Index.Find('l1', Old));
    V := FixtureValue(3);
    Index.Put('l1', V);
    Check(Index.Count = 2, 'Upsert cannot duplicate identity');
    Check(Index.Find('l1', V));
    Check(V.Target = 'https://example.invalid/v1/3');
    Check(Old.Target = 'https://example.invalid/v1/1', 'Copy survives publication');
    Check(not Index.Find('missing', V));
  finally Index.Free end;
end;

procedure TScaleTests.CatalogParityAndRestart;
var
  Temp: TLabTempDb;
  Catalog: TScaleCatalog;
  Mode: TScaleMode;
  V: TLinkValue;
  Target: RawUtf8;
begin
  Catalog := TScaleCatalog.Create(scMemory, 10, '-', False);
  try
    Check(Catalog.Resolve('l1', 1, Target) = loFound);
    Check(Target = 'https://example.invalid/v1/1');
    Check(Catalog.Mutate('l1', FixtureValue(2)) = loReadOnly);
  finally Catalog.Free end;
  for Mode := scResident to scSqlite do
  begin
    Temp := TLabTempDb.Create;
    try
      Catalog := TScaleCatalog.Create(Mode, 10, Temp.Path, False);
      try
        Check(Catalog.Ready);
        Check(Catalog.Resolve('l10', 1, Target) = loFound);
        Check(Target = 'https://example.invalid/v1/10');
        Check(Catalog.Resolve('missing', 1, Target) = loMissing);
        V := FixtureValue(2);
        V.Expires := 10;
        Check(Catalog.Mutate('l1', V) = loUpdated);
        Check(Catalog.Resolve('l1', 9, Target) = loFound);
        Check(Target = V.Target);
        Check(Catalog.Resolve('l1', 10, Target) = loMissing);
        V.Active := False;
        Check(Catalog.Mutate('l2', V) = loUpdated);
        Check(Catalog.Resolve('l2', 1, Target) = loMissing);
        Check(Catalog.Mutate('new', FixtureValue(3)) = loUpdated);
      finally Catalog.Free end;
      Catalog := TScaleCatalog.Create(Mode, 10, Temp.Path, True);
      try
        Check(Catalog.Resolve('l1', 9, Target) = loFound);
        Check(Target = 'https://example.invalid/v1/2');
        Check(Catalog.Resolve('l1', 10, Target) = loMissing);
        Check(Catalog.Resolve('l2', 1, Target) = loMissing);
        Check(Catalog.Resolve('new', 1, Target) = loFound);
        Check(Target = 'https://example.invalid/v1/3');
      finally Catalog.Free end;
      Check(Temp.Cleanup);
    finally Temp.Free end;
  end;
end;

procedure TScaleTests.ConcurrentPublication;
var
  Temp: TLabTempDb;
  Catalog: TScaleCatalog;
  A, B: TReadProbe;
  V: TLinkValue;
  Target: RawUtf8;
begin
  Temp := TLabTempDb.Create;
  try
    Catalog := TScaleCatalog.Create(scResident, 10, Temp.Path, False);
    A := nil;
    B := nil;
    try
      A := TReadProbe.Create(Catalog);
      A.Start;
      B := TReadProbe.Create(Catalog);
      B.Start;
      V := FixtureValue(1);
      V.Target := 'https://example.invalid/changed';
      Check(Catalog.Mutate('l1', V) = loUpdated);
      A.WaitFor;
      B.WaitFor;
      Check(not A.Failed);
      Check(not B.Failed);
      Check(Catalog.Resolve('l1', 1, Target) = loFound);
      Check(Target = V.Target, 'Read after commit/publication');
    finally
      // TThread.Destroy joins; readers have a finite iteration budget.
      B.Free;
      A.Free;
      Catalog.Free;
    end;
    Check(Temp.Cleanup);
  finally Temp.Free end;
end;

procedure TScaleTests.ReadWritePublication;
var
  Temp: TLabTempDb;
  Catalog: TScaleCatalog;
  A, B: TReadProbe;
  V: TLinkValue;
  Target: RawUtf8;
begin
  Temp := TLabTempDb.Create;
  try
    Catalog := TScaleCatalog.Create(scResident, 10, Temp.Path, False, slReadWrite);
    A := nil;
    B := nil;
    try
      A := TReadProbe.Create(Catalog);
      A.Start;
      B := TReadProbe.Create(Catalog);
      B.Start;
      V := FixtureValue(1);
      V.Target := 'https://example.invalid/changed';
      Check(Catalog.Mutate('l1', V) = loUpdated);
      A.WaitFor;
      B.WaitFor;
      Check(not A.Failed);
      Check(not B.Failed);
      Check(Catalog.Resolve('l1', 1, Target) = loFound);
      Check(Target = V.Target, 'Read after commit/publication');
      Check(Pos('resolved 4001'#10, string(Catalog.Metrics)) > 0,
        'Atomic hit accounting after join');
      Check(Pos('mutations 1'#10, string(Catalog.Metrics)) > 0);
    finally
      // TThread.Destroy joins; readers have a finite iteration budget.
      B.Free;
      A.Free;
      Catalog.Free;
    end;
    Check(Temp.Cleanup);
  finally Temp.Free end;
end;

procedure TScaleTests.FailedPublication;
var
  Policy: TScaleLockPolicy;
  Temp: TLabTempDb;
  Catalog: TScaleCatalog;
  Target: RawUtf8;
  V: TLinkValue;
begin
  for Policy := Low(TScaleLockPolicy) to High(TScaleLockPolicy) do
  begin
    Temp := TLabTempDb.Create;
    try
      V := FixtureValue(1);
      V.Target := 'https://example.invalid/committed';
      Catalog := TScaleCatalog.Create(scResident, 10, Temp.Path, False,
        Policy, True);
      try
        Check(Catalog.Mutate('l1', V) = loUnavailable);
        Check(not Catalog.Ready);
        Check(Catalog.Resolve('l1', 1, Target) = loUnavailable);
        Check(Target = '');
        Check(Catalog.Mutate('l2', FixtureValue(3)) = loUnavailable);
      finally Catalog.Free end;
      Catalog := TScaleCatalog.Create(scResident, 10, Temp.Path, True, Policy);
      try
        Check(Catalog.Ready);
        Check(Catalog.Resolve('l1', 1, Target) = loFound);
        Check(Target = V.Target, 'Rebuild uses committed database truth');
        Check(Catalog.Resolve('l2', 1, Target) = loFound);
        Check(Target = 'https://example.invalid/v1/2', 'Rejected mutation absent');
      finally Catalog.Free end;
      Check(Temp.Cleanup);
    finally Temp.Free end;
  end;
end;

procedure TScaleTests.ClickBufferOwnership;
var
  Q: TClickBuffer;
  Row: TClickEvent;
  S: TClickStats;
  Seq: Int64;
  Code: RawUtf8;
begin
  Q := TClickBuffer.Create(2);
  try
    Code := FixtureCode(123);
    Check(Q.Submit(Code, 10, Seq));
    Check(Seq = 1);
    Code := FixtureCode(456);
    Check(Q.Submit(Code, 11, Seq));
    Check(Seq = 2);
    Code := FixtureCode(999);
    Check(not Q.Submit(Code, 12, Seq));
    Check(Q.PopUntil(Row, 0) = cpRow);
    Check((Row.Code = 'l123') and (Row.Seq = 1) and (Row.Occurred = 10));
    // Dequeue alone does not release admission capacity.
    Check(not Q.Submit(Code, 12, Seq));
    Q.Complete(1, 10, 3);
    Check(Q.Submit(Code, 12, Seq));
    Check(Seq = 3);
    Q.Close;
    Check(not Q.Submit('l1', 13, Seq));
    Check(Q.PopUntil(Row, 0) = cpRow);
    Check((Row.Code = 'l456') and (Row.Seq = 2));
    Check(Q.PopUntil(Row, 0) = cpRow);
    Check((Row.Code = 'l999') and (Row.Seq = 3));
    Q.Complete(2, 20, 7);
    Check(Q.PopUntil(Row, 0) = cpStopped);
    S := Q.Snapshot;
    Check((S.Accepted = 3) and (S.Committed = 3) and (S.Rejected = 3));
    Check((S.Peak = 2) and (S.Pending = 0) and (S.Queued = 0));
    Check((S.Unconfirmed = 0) and not S.Failed);
    Check((S.BatchMax = 2) and (S.Batches = 2));
    Check((S.AppendUs = 30) and (S.AppendMaxUs = 20));
    Check((S.ApplyUs = 10) and (S.ApplyMaxUs = 7));
  finally Q.Free end;
end;

procedure TScaleTests.ClickDrainAndRollback;
var
  Temp: TLabTempDb;
  E: TClickEngine;
  S: TClickStats;
  Db: TSqlDataBase;
  I, Fault: Integer;
  N: Int64;
  Id, FirstId: RawUtf8;
  Inject: Boolean;
begin
  for Fault := 0 to 1 do
  begin
    Inject := Fault <> 0;
    Temp := TLabTempDb.Create;
    try
      E := TClickEngine.Create(Temp.Path, False, 64, Inject);
      try
        if Inject then
          Check(E.Submit('l1', 1, Id))
        else
          for I := 1 to 32 do
            Check(E.Submit(FixtureCode(I), I, Id));
        FirstId := Id;
        Check(E.Stop = not Inject);
        S := E.Snapshot;
        Check(S.Pending = 0);
        Check(S.Accepted = S.Committed + S.Unconfirmed);
        Check(S.Failed = Inject);
        if Inject then
          Check((S.Committed = 0) and (S.Unconfirmed = 1))
        else
          Check((S.Committed = 32) and (S.Unconfirmed = 0) and (S.Batches > 0));
        Check(not E.Submit('l2', 2, Id));
      finally E.Free end;
      Db := TSqlDataBase.Create(Temp.Path);
      try
        Db.Execute('SELECT count(*) FROM clicks', N);
        if Inject then Check(N = 0)
        else
        begin
          Check(N = 32);
          Db.Execute('SELECT count(*) FROM clicks WHERE code=''l''||seq AND occurred=seq', N);
          Check(N = 32, 'Exact managed payload transfer');
        end;
      finally Db.Free end;
      E := TClickEngine.Create(Temp.Path, True, 64);
      try
        Check(E.Submit('reopened', 33, Id));
        Check(Copy(FirstId, 1, 2) = '1:');
        Check(Id = '2:1', 'Run namespace not reused');
        Check(E.Stop);
      finally E.Free end;
      Check(Temp.Cleanup);
    finally Temp.Free end;
  end;
end;

procedure TScaleTests.DurableJournalRecovery;
var
  Temp: TLabTempDb;
  E: TClickEngine;
  Db: TSqlDataBase;
  Id: RawUtf8;
  N: Int64;
  Phase: Integer;
  S: TClickStats;
begin
  // Phase 0 rolls back append; phase 1 commits append but fails before ACK.
  for Phase := 0 to 1 do
  begin
    Temp := TLabTempDb.Create;
    try
      E := TClickEngine.Create(Temp.Path, False, 32, Phase = 0, True, Phase = 1);
      try
        Check(not E.Submit('l1', 42, Id), 'No ACK for failed/unconfirmed append');
        Check(Id = '');
        Check(not E.Stop);
        S := E.Snapshot;
        Check((S.WaitFailed = 1) and (S.WaitConfirmed = 0) and (S.WaitTimeout = 0));
        Check(S.DurableSeq = 0);
      finally E.Free end;
      Db := TSqlDataBase.Create(Temp.Path);
      try
        Db.Execute('SELECT count(*) FROM click_journal', N);
        Check(N = Phase);
        Db.Execute('SELECT count(*) FROM clicks', N);
        Check(N = 0);
        if Phase = 1 then
          // Matching already-applied identity: replay must not duplicate it.
          Db.Execute('INSERT INTO clicks SELECT * FROM click_journal');
      finally Db.Free end;
      E := TClickEngine.Create(Temp.Path, True, 32, False, True);
      try
        Check(E.Submit('l2', 43, Id));
        Check(Id = '2:1');
        Check(E.Stop);
        S := E.Snapshot;
        Check((S.DurableSeq = 1) and (S.WaitConfirmed = 1));
        Check((S.WaitFailed = 0) and (S.WaitTimeout = 0));
        Check((S.WaitUs >= S.WaitMaxUs) and (S.BatchMax = 1));
        Check((S.AppendUs >= S.AppendMaxUs) and (S.ApplyUs >= S.ApplyMaxUs));
      finally E.Free end;
      Db := TSqlDataBase.Create(Temp.Path);
      try
        Db.Execute('SELECT count(*) FROM clicks', N);
        Check(N = Phase + 1);
        Db.Execute('SELECT count(*) FROM click_journal', N);
        Check(N = 0);
        Db.Execute('SELECT count(*) FROM clicks WHERE run_id=2 AND seq=1 ' +
          'AND code=''l2'' AND occurred=43', N);
        Check(N = 1);
      finally Db.Free end;
      Check(Temp.Cleanup);
    finally Temp.Free end;
  end;
end;

procedure TScaleTests.DurableWaitNotifications;
var
  Q: TClickBuffer;
  A, B: TDurableWaitProbe;
  Seq1, Seq2: Int64;
  S: TClickStats;
  I, Phase: Integer;
  function AwaitRegistered(Count: Integer): Boolean;
  var
    J: Integer;
    Snapshot: TClickStats;
  begin
    for J := 1 to 2000 do
    begin
      Snapshot := Q.Snapshot;
      if Snapshot.Waiting = Count then Exit(True);
      Sleep(1);
    end;
    Result := False;
  end;
begin
  // Repeated paired registrations, partial watermark and close/drain, then
  // terminal failure. Tests observe registration, not a guessed sleep delay.
  for Phase := 0 to 1 do
    for I := 1 to 8 do
    begin
      Q := TClickBuffer.Create(2, cwEvent);
      A := nil;
      B := nil;
      try
        Check(Q.Submit('l1', 1, Seq1));
        Check(Q.Submit('l2', 2, Seq2));
        A := TDurableWaitProbe.Create(Q, Seq1);
        A.Start;
        B := TDurableWaitProbe.Create(Q, Seq2);
        B.Start;
        Check(AwaitRegistered(2), 'Both waiters registered');
        Q.ConfirmDurable(Seq1);
        A.WaitFor;
        Check(A.Confirmed and not A.Error);
        Check(AwaitRegistered(1), 'Higher sequence still registered');
        Q.Close; // admission stops, already admitted waiters must drain
        if Phase = 0 then Q.ConfirmDurable(Seq2)
        else Q.Fail;
        B.WaitFor;
        Check((B.Confirmed = (Phase = 0)) and not B.Error);
        S := Q.Snapshot;
        Check(S.Waiting = 0);
        Check(S.WaitConfirmed = 2 - Phase);
        Check(S.WaitFailed = Phase);
        Check(S.WaitTimeout = 0);
      finally
        Q.Fail;
        if A <> nil then begin A.WaitFor; A.Free end;
        if B <> nil then begin B.WaitFor; B.Free end;
        Q.Free;
      end;
    end;
  // Timeout unlinks before destruction; subsequent confirmation is safe.
  Q := TClickBuffer.Create(1, cwEvent);
  try
    Check(Q.Submit('l1', 1, Seq1));
    Check(not Q.WaitDurable(Seq1, 25));
    S := Q.Snapshot;
    Check((S.Waiting = 0) and (S.WaitTimeout = 1));
    Q.ConfirmDurable(Seq1);
    // Confirmation before registration must not be lost.
    Check(Q.WaitDurable(Seq1, 0));
    S := Q.Snapshot;
    Check((S.Waiting = 0) and (S.WaitConfirmed = 1));
  finally Q.Free end;
end;

procedure TScaleSuite.Scale;
begin
  AddCase(TScaleTests);
end;

function Serve: Integer;
var
  Port, Listeners, Workers, Count, I, ClickCapacity, PausePhase: Integer;
  Durable, DeferredResponse: Boolean;
  WaitPolicy: TClickWaitPolicy;
  AnalyticsMode: string;
  Mode: TScaleMode;
  Policy: TScaleLockPolicy;
  OptionName, Transport, Command, Action: string;
  Options: THttpServerOptions;
  Catalog: TScaleCatalog;
  Controller: TScaleHttp;
  Analytics: TClickEngine;
  Dispatcher: TDeferredDispatcher;
  Servers: array of THttpServerSocketGeneric;
  ServerClass: THttpServerSocketGenericClass;
  Address: RawUtf8;
begin
  Result := 2;
  if ((ParamCount <> 10) and (ParamCount <> 11) and (ParamCount <> 14) and (ParamCount <> 15) and (ParamCount <> 16) and (ParamCount <> 17)) or
    (ParamStr(1) <> 'serve') then Exit;
  Policy := slCritical;
  if ParamCount >= 11 then
  begin
    if ParamStr(11) = 'rw' then Policy := slReadWrite
    else if ParamStr(11) <> 'critical' then Exit;
  end;
  if not TryStrToInt(ParamStr(2), Port) or
    not TryStrToInt(ParamStr(3), Listeners) or
    not TryStrToInt(ParamStr(4), Workers) or
    not TryStrToInt(ParamStr(6), Count) then Exit;
  if (Port < 1024) or (Port > 65535) or (Listeners < 1) or (Listeners > 4) or
     (Workers < 1) or (Workers > 32) or (Workers * Listeners > 32) or
     ((Workers * Listeners > 16) and ((Listeners <> 1) or
       (ParamStr(10) <> 'async') or (ParamStr(12) <> 'durable'))) or
     (Count < 1) or (Count > SCALE_MAX_LINKS) then Exit;
  if ParamStr(5) = 'memory' then Mode := scMemory
  else if ParamStr(5) = 'resident' then Mode := scResident
  else if ParamStr(5) = 'sqlite' then Mode := scSqlite
  else Exit;
  if (Policy = slReadWrite) and (Mode = scSqlite) then Exit;
  Action := ParamStr(8);
  if (Action <> 'new') and (Action <> 'reopen') then Exit;
  ClickCapacity := 0;
  PausePhase := 0;
  Durable := False;
  WaitPolicy := cwPoll;
  AnalyticsMode := 'off';
  if ParamCount >= 14 then
  begin
    AnalyticsMode := ParamStr(12);
    if AnalyticsMode = 'durable-before' then PausePhase := 1
    else if AnalyticsMode = 'durable-after' then PausePhase := 2;
    Durable := (AnalyticsMode = 'durable') or (PausePhase <> 0);
    if ((AnalyticsMode <> 'async') and not Durable) or (Mode = scMemory) or
      not TryStrToInt(ParamStr(14), ClickCapacity) then Exit;
    if (ClickCapacity < 1) or (ClickCapacity > 65536) or
      (ExpandFileName(ParamStr(7)) = ExpandFileName(ParamStr(13))) then Exit;
  end;
  if ParamCount >= 15 then
  begin
    if not Durable then Exit;
    if ParamStr(15) = 'event' then WaitPolicy := cwEvent
    else if ParamStr(15) <> 'poll' then Exit;
  end;
  DeferredResponse := ParamCount >= 16;
  if DeferredResponse and ((ParamStr(16) <> 'deferred') or not Durable or
    (Listeners <> 1) or (ParamStr(10) <> 'async')) then Exit;
  OptionName := ParamStr(9);
  Transport := ParamStr(10);
  Options := [];
  if OptionName = 'smooth' then Include(Options, hsoThreadSmooting)
  else if OptionName = 'affinity' then Include(Options, hsoThreadCpuAffinity)
  else if OptionName <> 'baseline' then Exit;
  if Transport = 'async' then ServerClass := THttpAsyncServer
  else if (Transport = 'sync') and (Listeners = 1) and (Options = []) then
    ServerClass := THttpServer
  else Exit;
  if Listeners > 1 then Include(Options, hsoReusePort);
  Catalog := nil;
  Controller := nil;
  Analytics := nil;
  Dispatcher := nil;
  try
    try
      Catalog := TScaleCatalog.Create(Mode, Count, ParamStr(7), Action = 'reopen', Policy);
      Catalog.ReportStorage;
      if ClickCapacity > 0 then
        Analytics := TClickEngine.Create(ParamStr(13), Action = 'reopen', ClickCapacity,
          False, Durable, False, PausePhase, WaitPolicy);
      if DeferredResponse then Dispatcher := TDeferredDispatcher.Create(Analytics, ClickCapacity);
      Controller := TScaleHttp.Create(Catalog, Analytics, Dispatcher);
      if ParamCount = 17 then
      begin
        // Explicit bind is used only by the isolated SCALE-01D5E LAN test.
        // Keep the default loopback binding for every existing invocation.
        if (ParamStr(17) = '') or (Pos(':', ParamStr(17)) > 0) or
           (Pos(' ', ParamStr(17)) > 0) then
          raise Exception.Create('Invalid bind IPv4 address');
        Address := RawUtf8(ParamStr(17) + ':' + IntToStr(Port));
      end
      else
        Address := RawUtf8('127.0.0.1:' + IntToStr(Port));
      SetLength(Servers, Listeners);
      for I := 0 to High(Servers) do
      begin
        Servers[I] := ServerClass.Create(Address, nil, nil, 'scale-01',
          Workers, 30000, Options);
        Servers[I].MaximumAllowedContentLength := 1024;
        Servers[I].OnRequest := Controller.Handle;
        Servers[I].WaitStarted(10);
      end;
      {$ifdef FPC_X64MM}
      WriteLn('ALLOCATOR ', Trim(FPCMM_FLAGS));
      {$else}
      WriteLn('ALLOCATOR RTL');
      {$endif}
      if Policy = slReadWrite then WriteLn('LOCK_POLICY rw')
      else WriteLn('LOCK_POLICY critical');
      WriteLn('ANALYTICS_MODE ', AnalyticsMode);
      if WaitPolicy = cwEvent then WriteLn('WAIT_POLICY event')
      else WriteLn('WAIT_POLICY poll');
      if DeferredResponse then WriteLn('RESPONSE_POLICY deferred')
      else WriteLn('RESPONSE_POLICY blocking');
      WriteLn('READY scale-01 ', Port, ' listeners=', Listeners, ' workers=', Workers);
      Flush(Output);
      ReadLn(Command);
      Result := 0;
    finally
      // Close dispatcher admission and join while HTTP server and DB worker live.
      if Dispatcher <> nil then
        if not Dispatcher.Stop then Result := 1;
      for I := High(Servers) downto 0 do Servers[I].Free;
      Controller.Free;
      if Dispatcher <> nil then
      begin
        WriteLn('DEFERRED_FINAL');
        Write(Dispatcher.Metrics);
        Flush(Output);
      end;
      Dispatcher.Free;
      try
        if Analytics <> nil then
        begin
          if not Analytics.Stop then Result := 1;
          WriteLn('ANALYTICS_FINAL');
          Write(Analytics.Metrics);
          Flush(Output);
        end;
      finally
        Analytics.Free;
        Catalog.Free;
      end;
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message);
      Result := 1;
    end;
  end;
end;

begin
  if ParamCount = 0 then RunNativeSuite(TScaleSuite, 'SCALE-01 - native catalog')
  else
  begin
    ExitCode := Serve;
    if ExitCode = 2 then
      WriteLn(StdErr, 'Usage: serve port listeners workers memory|resident|sqlite count db|- new|reopen baseline|smooth|affinity sync|async [critical|rw [async|durable|durable-before|durable-after click-db capacity [poll|event [deferred [bind-ip]]]]]]');
  end;
end.
