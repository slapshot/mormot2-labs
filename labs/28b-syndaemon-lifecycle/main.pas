program Lab28BSynDaemonLifecycle;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, Classes, BaseUnix,
  mormot.core.test, lab.native.runner,
  mormot.core.base, mormot.core.os, mormot.core.log, mormot.core.fmt,
  mormot.app.daemon,
  lab.daemon.recorder, lab.daemon.runtime, lab.daemon.app;

type
  // Owns a private temporary directory; removed recursively on Free.
  TLabTempDir = class
  private
    FDir: string;
    procedure DeleteTree(const Dir: string);
  public
    constructor Create;
    destructor Destroy; override;
    property Path: string read FDir;
  end;

  TDaemonLifecycleTests = class(TSynTestCase)
  published
    procedure OrdinaryLifecycleDoubleStop;
    procedure PartialStartupFault;
    procedure DestroyWithoutStart;
    procedure SettingsOwnershipClassOverload;
    procedure SettingsOwnershipInstanceOverload;
    procedure ConstructorFailureCleanup;
    procedure SettingsPersistence;
  end;

  TLabSuite = class(TSynTests)
  published
    procedure DaemonLifecycle;
  end;

{ TLabTempDir }

constructor TLabTempDir.Create;
var G: TGUID; D: string;
begin
  inherited Create;
  if CreateGUID(G) <> 0 then
    raise Exception.Create('Cannot generate fixture identity');
  D := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'mormot-lab28b-' + GUIDToString(G);
  if not CreateDir(D) then
    raise Exception.Create('Cannot create private fixture directory');
  FDir := IncludeTrailingPathDelimiter(D);
end;

procedure TLabTempDir.DeleteTree(const Dir: string);
var R: TSearchRec; P: string;
begin
  if FindFirst(Dir + '*', faAnyFile, R) = 0 then
    try
      repeat
        if (R.Name = '.') or (R.Name = '..') then Continue;
        P := Dir + R.Name;
        if (R.Attr and faDirectory) <> 0 then
        begin
          DeleteTree(IncludeTrailingPathDelimiter(P));
          RemoveDir(P);
        end
        else
          DeleteFile(P);
      until FindNext(R) <> 0;
    finally
      FindClose(R);
    end;
end;

destructor TLabTempDir.Destroy;
begin
  if FDir <> '' then
  begin
    DeleteTree(FDir);
    RemoveDir(ExcludeTrailingPathDelimiter(FDir));
    FDir := '';
  end;
  inherited Destroy;
end;

{ TDaemonLifecycleTests }

// C01 + C02: one Start per run, Stop invoked by the run primitive and again
// by Destroy. The POSIX interception is installed process-wide and cannot be
// removed: SIGINT/SIGTERM no longer kill this suite process afterwards.
procedure TDaemonLifecycleTests.OrdinaryLifecycleDoubleStop;
var T: TLabTempDir; D: TLabDaemon; S: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  SynDaemonTerminated := 0;
  T := TLabTempDir.Create;
  try
    S := TLabDaemonSettingsProbe.Create;
    S.RuntimeSlots := 2;
    D := TLabDaemon.Create(S, T.Path); // instance overload: in-memory settings
    try
      SynDaemonIntercept(nil); // must precede the self-directed signal
      Check(fpKill(fpGetPid, SIGTERM) = 0, 'C01: self-signal delivered');
      RunUntilSigTerminated(D, false, D.Start, D.Stop, nil, 'lab28b-native');
      Check(SynDaemonTerminated = SIGTERM, 'C01: SIGTERM recorded in flag');
      Check(D.Runtime = nil, 'C01: runtime released by Stop');
      Check(LabEvents.Count('DAEMON_START') = 1, 'C01: Start invoked once');
      Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C01: Stop invoked once by run');
      Check(LabEvents.Count('RUNTIME_READY') = 1, 'C01: resources acquired');
      Check(LabEvents.IndexOf('DAEMON_START') <
            LabEvents.IndexOf('DAEMON_STOP sig=15'), 'C01: Start before Stop');
    finally
      D.Free; // C02: Destroy -> SaveIfNeeded + Stop + settings release
    end;
    Check(LabEvents.Count('DAEMON_STOP sig=') = 2, 'C02: Stop invoked twice');
    Check(LabEvents.Count('DAEMON_STOP_NOOP') = 1, 'C02: second Stop is a no-op');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C02: settings owned and freed');
    Check(LabEvents.IndexOf('DAEMON_DESTROY_BEGIN') <
          LabEvents.IndexOf('DAEMON_DESTROY_END'), 'C02: destroy markers ordered');
  finally
    T.Free;
  end;
  SynDaemonTerminated := 0;
end;

// C03 (native half): the runtime releases partial acquisitions on fault and
// Stop tolerates the never-ready state without double free.
procedure TDaemonLifecycleTests.PartialStartupFault;
var R: TSyntheticRuntime; Raised_: Boolean;
begin
  LabEvents.Reset;
  R := TSyntheticRuntime.Create(3);
  try
    Raised_ := False;
    try
      R.Start(1); // fail after the first acquisition
    except
      on ELabFault do Raised_ := True;
    end;
    Check(Raised_, 'C03: injected fault propagates');
    Check(R.Acquired = 0, 'C03: partial resources released');
    Check(LabEvents.Count('ACQUIRED') = 1, 'C03: one acquisition before fault');
    Check(LabEvents.Count('PARTIAL_RELEASE') = 1, 'C03: partial release recorded');
    Check(LabEvents.Count('FAULT_POINT') = 1, 'C03: fault point recorded');
    Check(not R.Running, 'C03: runtime not running');
    R.Stop; // Stop on partial/never-started state
    Check(R.StopCalls = 1, 'C03: Stop on partial state');
    Check(LabEvents.Count('RUNTIME_STOP_NOOP') = 1, 'C03: Stop is a no-op');
    R.Stop; // idempotent
    Check(R.StopCalls = 2, 'C03: Stop idempotent');
  finally
    R.Free;
  end;
end;

// C04: Destroy without Start still calls Stop exactly once.
procedure TDaemonLifecycleTests.DestroyWithoutStart;
var T: TLabTempDir; D: TLabDaemon; S: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  T := TLabTempDir.Create;
  try
    S := TLabDaemonSettingsProbe.Create;
    D := TLabDaemon.Create(S, T.Path);
    D.Free;
    Check(LabEvents.Count('DAEMON_START') = 0, 'C04: Start never invoked');
    Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C04: Stop invoked by Destroy');
    Check(LabEvents.Count('DAEMON_STOP_NOOP') = 1, 'C04: Stop tolerates never-started');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C04: settings freed');
  finally
    T.Free;
  end;
end;

// C05a: class overload creates, loads and owns the settings instance;
// Destroy persists (first save) and frees it.
procedure TDaemonLifecycleTests.SettingsOwnershipClassOverload;
var T: TLabTempDir; D: TLabDaemon; Fn: TFileName;
begin
  LabEvents.Reset;
  T := TLabTempDir.Create;
  try
    D := TLabDaemon.Create(TLabDaemonSettingsProbe, T.Path, T.Path,
      T.Path + 'logs', '.settings', 'lab28b');
    try
      Check(D.Settings <> nil, 'C05a: settings created');
      Check(D.Settings is TLabDaemonSettingsProbe, 'C05a: settings class honored');
      Check(TLabDaemonSettings(D.Settings).RuntimeSlots = 3, 'C05a: defaults kept');
      Check(D.SettingsFolderName = T.Path, 'C05a: settings folder');
    finally
      D.Free;
    end;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C05a: settings freed by daemon');
    Fn := T.Path + 'lab28b.settings';
    Check(FileExists(Fn), 'C05a/C06: first SaveIfNeeded wrote the file');
    Check(Pos('"RuntimeSlots"', StringFromFile(Fn)) > 0,
      'C05a: serialized content contains published property');
  finally
    T.Free;
  end;
end;

// C05b: instance overload takes ownership of the supplied settings.
procedure TDaemonLifecycleTests.SettingsOwnershipInstanceOverload;
var T: TLabTempDir; D: TLabDaemon; S: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  T := TLabTempDir.Create;
  try
    S := TLabDaemonSettingsProbe.Create;
    D := TLabDaemon.Create(S, T.Path);
    Check(D.Settings = S, 'C05b: supplied settings retained');
    D.Free;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1,
      'C05b: daemon freed the supplied settings');
  finally
    T.Free;
  end;
end;

// C05c: a failing constructor must not leak; characterize whether FPC runs
// the destructor (observed contract is recorded in the evidence file).
procedure TDaemonLifecycleTests.ConstructorFailureCleanup;
var T: TLabTempDir; D: TLabDaemon; Caught: Boolean;
begin
  LabEvents.Reset;
  T := TLabTempDir.Create;
  try
    Caught := False;
    try
      // /proc cannot host the work folder: NormalizeDirectoryExists raises
      D := TLabDaemon.Create(TLabDaemonSettingsProbe, '/proc/lab28b-invalid',
        T.Path, T.Path);
      D.Free;
    except
      on EDaemon do Caught := True;
    end;
    Check(Caught, 'C05c: EDaemon raised for invalid work folder');
    Check(LabEvents.Count('DAEMON_DESTROY_BEGIN') = 1,
      'C05c: FPC runs Destroy on constructor failure');
    Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C05c: Stop ran on partial object');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 0,
      'C05c: failure precedes settings allocation');
  finally
    T.Free;
  end;
end;

// C06: LoadFromFile, SaveIfNeeded, mutation, fsoDisableSaveIfNeeded and
// in-memory settings, with content comparison before and after.
procedure TDaemonLifecycleTests.SettingsPersistence;
var T: TLabTempDir; D: TLabDaemon; S: TLabDaemonSettingsProbe;
    Fn: TFileName; Before_, After_: RawUtf8;
begin
  LabEvents.Reset;
  T := TLabTempDir.Create;
  try
    Fn := T.Path + 'lab28b.settings';
    Check(FileFromString('{"RuntimeSlots":5,"ServiceName":"c06-saved"}', Fn),
      'C06: fixture written');
    Before_ := StringFromFile(Fn);
    D := TLabDaemon.Create(TLabDaemonSettingsProbe, T.Path, T.Path,
      T.Path + 'logs', '.settings', 'lab28b');
    try
      Check(TLabDaemonSettings(D.Settings).RuntimeSlots = 5, 'C06: LoadFromFile value');
      Check(D.Settings.ServiceName = 'c06-saved', 'C06: LoadFromFile name');
      Check(D.Settings.InitialFileHash <> 0, 'C06: initial hash captured');
      TLabDaemonSettings(D.Settings).RuntimeSlots := 7;
    finally
      D.Free; // SaveIfNeeded on mutation
    end;
    After_ := StringFromFile(Fn);
    Check(After_ <> Before_, 'C06: mutated settings persisted');
    S := TLabDaemonSettingsProbe.Create;
    try
      Check(S.LoadFromFile(Fn), 'C06: reload succeeds');
      Check(S.RuntimeSlots = 7, 'C06: mutation round-trips');
    finally
      S.Free;
    end;
    // fsoDisableSaveIfNeeded: mutation must not touch the file
    D := TLabDaemon.Create(TLabDaemonSettingsProbe, T.Path, T.Path,
      T.Path + 'logs', '.settings', 'lab28b', [fsoDisableSaveIfNeeded]);
    try
      TLabDaemonSettings(D.Settings).RuntimeSlots := 9;
    finally
      D.Free;
    end;
    Check(StringFromFile(Fn) = After_, 'C06: fsoDisableSaveIfNeeded keeps content');
    // in-memory settings: no file name, SaveIfNeeded is a no-op
    S := TLabDaemonSettingsProbe.Create;
    D := TLabDaemon.Create(S, T.Path);
    try
      Check(S.FileName = '', 'C06: in-memory has no file name');
      Check(not S.SaveIfNeeded, 'C06: in-memory SaveIfNeeded returns false');
    finally
      D.Free;
    end;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 4, 'C06: every settings freed once');
  finally
    T.Free;
  end;
end;

procedure TLabSuite.DaemonLifecycle;
begin
  AddCase(TDaemonLifecycleTests);
end;

{ process modes for the black-box harness }

function ModeDaemon(const WorkDir, PidDir, Switch: string): integer;
var D: TLabDaemon; Cmd: TExecuteCommandLineCmd;
begin
  result := 2;
  if Switch = '--run' then Cmd := cRun
  else if Switch = '--fork' then Cmd := cFork
  else if Switch = '--kill' then Cmd := cKill
  else if Switch = '--silentkill' then Cmd := cSilentKill
  else if Switch = '--state' then Cmd := cState
  else exit;
  RunUntilSigTerminatedPidFilePath := PidDir;
  D := TLabDaemon.Create(TLabDaemonSettingsProbe, WorkDir, WorkDir,
    WorkDir + 'logs', '.settings', 'lab28b');
  try
    if GetEnvironmentVariable('LAB28B_HANDLERLOG') = '1' then
      // make the signal-handler logging path effective for sllInfo too
      TLabDaemonLog.Family.Level := TLabDaemonLog.Family.Level + [sllInfo];
    D.Command(Cmd); // sets ExitCode on failure or state
    result := ExitCode;
  finally
    D.Free;
  end;
end;

function ModeDestroyOnly(const WorkDir: string): integer;
var D: TLabDaemon; S: TLabDaemonSettingsProbe;
begin
  S := TLabDaemonSettingsProbe.Create;
  D := TLabDaemon.Create(S, WorkDir);
  D.Free;
  WriteLn('PASS destroy-only');
  result := 0;
end;

function ModeIdle(const WaitMode: string): integer;
var T0, T1: Int64; Iterations: Int64;
begin
  result := 2;
  if (WaitMode <> 'sync') and (WaitMode <> 'futex') then exit;
  SynDaemonIntercept(nil);
  WriteLn('READY idle ', WaitMode);
  Flush(Output);
  QueryPerformanceMicroSeconds(T0);
  Iterations := 0;
  if WaitMode = 'sync' then
    while SynDaemonTerminated = 0 do
    begin
      CheckSynchronize(100); // same primitive as RunUntilSigTerminated main thread
      inc(Iterations);
    end
  else if Assigned(OsWaitOnValue) then
    OsWaitOnValue(PCardinal(@SynDaemonTerminated), 0, INFINITE)
  else
    while SynDaemonTerminated = 0 do
    begin
      SleepHiRes(10);
      inc(Iterations);
    end;
  QueryPerformanceMicroSeconds(T1);
  WriteLn(Format('IDLE_EXIT sig=%d wait_us=%d iterations=%d',
    [SynDaemonTerminated, T1 - T0, Iterations]));
  result := 0;
end;

function ModeLogSpin(UseLog: Boolean; const WorkDir: string): integer;
var i: Int64; Fam: TSynLogFamily;
begin
  Fam := TLabDaemonLog.Family; // dedicated family, isolated from TSynLog
  Fam.DestinationPath := WorkDir;
  Fam.PerThreadLog := ptIdentifiedInOneFile;
  // sllExceptionOS included: DoShutDown logs SIGQUIT/SIGABRT at that level,
  // so the QUIT/ABRT trials exercise the in-handler logging path too.
  Fam.Level := [sllInfo, sllExceptionOS]; // set last, as documented by SetLog
  if UseLog then
    SynDaemonIntercept(TLabDaemonLog.DoLog) // same callback as Command(cRun)
  else
    SynDaemonIntercept(nil);
  WriteLn('READY logspin ', UseLog);
  Flush(Output);
  i := 0;
  while SynDaemonTerminated = 0 do
  begin
    if UseLog then
      TLabDaemonLog.DoLog(sllInfo, 'spin %', [i], nil);
    inc(i);
    if i > 2000000 then
      SleepHiRes(1); // bound disk usage if the signal is late
  end;
  WriteLn(Format('LOGSPIN_EXIT sig=%d iterations=%d', [SynDaemonTerminated, i]));
  result := 0;
end;

function Run: integer;
var Mode: string;
begin
  result := 2;
  Mode := ParamStr(1);
  try
    if (Mode = 'daemon') and (ParamCount = 4) then
      result := ModeDaemon(ParamStr(2), ParamStr(3), ParamStr(4))
    else if (Mode = 'destroy-only') and (ParamCount = 2) then
      result := ModeDestroyOnly(ParamStr(2))
    else if (Mode = 'idle') and (ParamCount = 2) then
      result := ModeIdle(ParamStr(2))
    else if (Mode = 'logspin') and (ParamCount = 3) then
      result := ModeLogSpin(ParamStr(2) = 'log', ParamStr(3))
    else
      exit;
    if result = 0 then
      WriteLn('PASS Lab 28B ', Mode);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message);
      result := 1;
    end;
  end;
end;

begin
  if ParamCount = 0 then
    RunNativeSuite(TLabSuite, 'Lab 28B - TSynDaemon lifecycle')
  else
    ExitCode := Run;
end.
