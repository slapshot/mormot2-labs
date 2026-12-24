program Lab28BSynDaemonLifecycle;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,
  Classes,
  BaseUnix,
  mormot.core.test,
  lab.native.runner,
  mormot.core.base,
  mormot.core.os,
  mormot.core.log,
  mormot.core.fmt,
  mormot.app.daemon,
  lab.daemon.recorder,
  lab.daemon.runtime,
  lab.daemon.app;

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
var
  Guid: TGUID;
  BaseDir: string;
begin
  inherited Create;
  if CreateGUID(Guid) <> 0 then
  begin
    raise Exception.Create('Cannot generate fixture identity');
  end;
  BaseDir := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'mormot-lab28b-' + GUIDToString(Guid);
  if not CreateDir(BaseDir) then
  begin
    raise Exception.Create('Cannot create private fixture directory');
  end;
  FDir := IncludeTrailingPathDelimiter(BaseDir);
end;

procedure TLabTempDir.DeleteTree(const Dir: string);
var
  Found: TSearchRec;
  FullPath: string;
begin
  if FindFirst(Dir + '*', faAnyFile, Found) = 0 then
  begin
    try
      repeat
        if (Found.Name = '.') or (Found.Name = '..') then
        begin
          Continue;
        end;
        FullPath := Dir + Found.Name;
        if (Found.Attr and faDirectory) <> 0 then
        begin
          DeleteTree(IncludeTrailingPathDelimiter(FullPath));
          RemoveDir(FullPath);
        end
        else
        begin
          DeleteFile(FullPath);
        end;
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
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
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  Settings: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  SynDaemonTerminated := 0;
  Fixture := TLabTempDir.Create;
  try
    Settings := TLabDaemonSettingsProbe.Create;
    Settings.RuntimeSlots := 2;
    Daemon := TLabDaemon.Create(Settings, Fixture.Path); // instance overload
    try
      SynDaemonIntercept(nil); // must precede the self-directed signal
      Check(fpKill(fpGetPid, SIGTERM) = 0, 'C01: self-signal delivered');
      RunUntilSigTerminated(Daemon, false, Daemon.Start, Daemon.Stop, nil,
        'lab28b-native');
      Check(SynDaemonTerminated = SIGTERM, 'C01: SIGTERM recorded in flag');
      Check(Daemon.Runtime = nil, 'C01: runtime released by Stop');
      Check(LabEvents.Count('DAEMON_START') = 1, 'C01: Start invoked once');
      Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C01: Stop invoked once by run');
      Check(LabEvents.Count('RUNTIME_READY') = 1, 'C01: resources acquired');
      Check(LabEvents.IndexOf('DAEMON_START') <
            LabEvents.IndexOf('DAEMON_STOP sig=15'), 'C01: Start before Stop');
    finally
      Daemon.Free; // C02: Destroy -> SaveIfNeeded + Stop + settings release
    end;
    Check(LabEvents.Count('DAEMON_STOP sig=') = 2, 'C02: Stop invoked twice');
    Check(LabEvents.Count('DAEMON_STOP_NOOP') = 1, 'C02: second Stop is a no-op');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C02: settings owned and freed');
    Check(LabEvents.IndexOf('DAEMON_DESTROY_BEGIN') <
          LabEvents.IndexOf('DAEMON_DESTROY_END'), 'C02: destroy markers ordered');
  finally
    Fixture.Free;
  end;
  SynDaemonTerminated := 0;
end;

// C03 (native half): the runtime releases partial acquisitions on fault and
// Stop tolerates the never-ready state without double free.
procedure TDaemonLifecycleTests.PartialStartupFault;
var
  Worker: TSyntheticRuntime;
  FaultRaised: Boolean;
begin
  LabEvents.Reset;
  Worker := TSyntheticRuntime.Create(3);
  try
    FaultRaised := False;
    try
      Worker.Start(1); // fail after the first acquisition
    except
      on ELabFault do
      begin
        FaultRaised := True;
      end;
    end;
    Check(FaultRaised, 'C03: injected fault propagates');
    Check(Worker.Acquired = 0, 'C03: partial resources released');
    Check(LabEvents.Count('ACQUIRED') = 1, 'C03: one acquisition before fault');
    Check(LabEvents.Count('PARTIAL_RELEASE') = 1, 'C03: partial release recorded');
    Check(LabEvents.Count('FAULT_POINT') = 1, 'C03: fault point recorded');
    Check(not Worker.Running, 'C03: runtime not running');
    Worker.Stop; // Stop on partial/never-started state
    Check(Worker.StopCalls = 1, 'C03: Stop on partial state');
    Check(LabEvents.Count('RUNTIME_STOP_NOOP') = 1, 'C03: Stop is a no-op');
    Worker.Stop; // idempotent
    Check(Worker.StopCalls = 2, 'C03: Stop idempotent');
  finally
    Worker.Free;
  end;
end;

// C04: Destroy without Start still calls Stop exactly once.
procedure TDaemonLifecycleTests.DestroyWithoutStart;
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  Settings: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  Fixture := TLabTempDir.Create;
  try
    Settings := TLabDaemonSettingsProbe.Create;
    Daemon := TLabDaemon.Create(Settings, Fixture.Path);
    Daemon.Free;
    Check(LabEvents.Count('DAEMON_START') = 0, 'C04: Start never invoked');
    Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C04: Stop invoked by Destroy');
    Check(LabEvents.Count('DAEMON_STOP_NOOP') = 1, 'C04: Stop tolerates never-started');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C04: settings freed');
  finally
    Fixture.Free;
  end;
end;

// C05a: class overload creates, loads and owns the settings instance;
// Destroy persists (first save) and frees it.
procedure TDaemonLifecycleTests.SettingsOwnershipClassOverload;
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  SettingsFile: TFileName;
begin
  LabEvents.Reset;
  Fixture := TLabTempDir.Create;
  try
    Daemon := TLabDaemon.Create(TLabDaemonSettingsProbe, Fixture.Path,
      Fixture.Path, Fixture.Path + 'logs', '.settings', 'lab28b');
    try
      Check(Daemon.Settings <> nil, 'C05a: settings created');
      Check(Daemon.Settings is TLabDaemonSettingsProbe, 'C05a: settings class honored');
      Check(TLabDaemonSettings(Daemon.Settings).RuntimeSlots = 3, 'C05a: defaults kept');
      Check(Daemon.SettingsFolderName = Fixture.Path, 'C05a: settings folder');
    finally
      Daemon.Free;
    end;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1, 'C05a: settings freed by daemon');
    SettingsFile := Fixture.Path + 'lab28b.settings';
    Check(FileExists(SettingsFile), 'C05a/C06: first SaveIfNeeded wrote the file');
    Check(Pos('"RuntimeSlots"', StringFromFile(SettingsFile)) > 0,
      'C05a: serialized content contains published property');
  finally
    Fixture.Free;
  end;
end;

// C05b: instance overload takes ownership of the supplied settings.
procedure TDaemonLifecycleTests.SettingsOwnershipInstanceOverload;
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  Settings: TLabDaemonSettingsProbe;
begin
  LabEvents.Reset;
  Fixture := TLabTempDir.Create;
  try
    Settings := TLabDaemonSettingsProbe.Create;
    Daemon := TLabDaemon.Create(Settings, Fixture.Path);
    Check(Daemon.Settings = Settings, 'C05b: supplied settings retained');
    Daemon.Free;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 1,
      'C05b: daemon freed the supplied settings');
  finally
    Fixture.Free;
  end;
end;

// C05c: a failing constructor must not leak; characterize whether FPC runs
// the destructor (observed contract is recorded in the evidence file).
procedure TDaemonLifecycleTests.ConstructorFailureCleanup;
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  ErrorCaught: Boolean;
begin
  LabEvents.Reset;
  Fixture := TLabTempDir.Create;
  try
    ErrorCaught := False;
    try
      // /proc cannot host the work folder: NormalizeDirectoryExists raises
      Daemon := TLabDaemon.Create(TLabDaemonSettingsProbe, '/proc/lab28b-invalid',
        Fixture.Path, Fixture.Path);
      Daemon.Free;
    except
      on EDaemon do
      begin
        ErrorCaught := True;
      end;
    end;
    Check(ErrorCaught, 'C05c: EDaemon raised for invalid work folder');
    Check(LabEvents.Count('DAEMON_DESTROY_BEGIN') = 1,
      'C05c: FPC runs Destroy on constructor failure');
    Check(LabEvents.Count('DAEMON_STOP sig=') = 1, 'C05c: Stop ran on partial object');
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 0,
      'C05c: failure precedes settings allocation');
  finally
    Fixture.Free;
  end;
end;

// C06: LoadFromFile, SaveIfNeeded, mutation, fsoDisableSaveIfNeeded and
// in-memory settings, with content comparison before and after.
procedure TDaemonLifecycleTests.SettingsPersistence;
var
  Fixture: TLabTempDir;
  Daemon: TLabDaemon;
  Settings: TLabDaemonSettingsProbe;
  SettingsFile: TFileName;
  ContentBefore, ContentAfter: RawUtf8;
begin
  LabEvents.Reset;
  Fixture := TLabTempDir.Create;
  try
    SettingsFile := Fixture.Path + 'lab28b.settings';
    Check(FileFromString('{"RuntimeSlots":5,"ServiceName":"c06-saved"}', SettingsFile),
      'C06: fixture written');
    ContentBefore := StringFromFile(SettingsFile);
    Daemon := TLabDaemon.Create(TLabDaemonSettingsProbe, Fixture.Path,
      Fixture.Path, Fixture.Path + 'logs', '.settings', 'lab28b');
    try
      Check(TLabDaemonSettings(Daemon.Settings).RuntimeSlots = 5,
        'C06: LoadFromFile value');
      Check(Daemon.Settings.ServiceName = 'c06-saved', 'C06: LoadFromFile name');
      Check(Daemon.Settings.InitialFileHash <> 0, 'C06: initial hash captured');
      TLabDaemonSettings(Daemon.Settings).RuntimeSlots := 7;
    finally
      Daemon.Free; // SaveIfNeeded on mutation
    end;
    ContentAfter := StringFromFile(SettingsFile);
    Check(ContentAfter <> ContentBefore, 'C06: mutated settings persisted');
    Settings := TLabDaemonSettingsProbe.Create;
    try
      Check(Settings.LoadFromFile(SettingsFile), 'C06: reload succeeds');
      Check(Settings.RuntimeSlots = 7, 'C06: mutation round-trips');
    finally
      Settings.Free;
    end;
    // fsoDisableSaveIfNeeded: mutation must not touch the file
    Daemon := TLabDaemon.Create(TLabDaemonSettingsProbe, Fixture.Path,
      Fixture.Path, Fixture.Path + 'logs', '.settings', 'lab28b',
      [fsoDisableSaveIfNeeded]);
    try
      TLabDaemonSettings(Daemon.Settings).RuntimeSlots := 9;
    finally
      Daemon.Free;
    end;
    Check(StringFromFile(SettingsFile) = ContentAfter,
      'C06: fsoDisableSaveIfNeeded keeps content');
    // in-memory settings: no file name, SaveIfNeeded is a no-op
    Settings := TLabDaemonSettingsProbe.Create;
    Daemon := TLabDaemon.Create(Settings, Fixture.Path);
    try
      Check(Settings.FileName = '', 'C06: in-memory has no file name');
      Check(not Settings.SaveIfNeeded, 'C06: in-memory SaveIfNeeded returns false');
    finally
      Daemon.Free;
    end;
    Check(LabEvents.Count('SETTINGS_DESTROYED') = 4, 'C06: every settings freed once');
  finally
    Fixture.Free;
  end;
end;

procedure TLabSuite.DaemonLifecycle;
begin
  AddCase(TDaemonLifecycleTests);
end;

{ process modes for the black-box harness }

function ModeDaemon(const WorkDir, PidDir, Switch: string): integer;
var
  Daemon: TLabDaemon;
  Cmd: TExecuteCommandLineCmd;
begin
  result := 2;
  if Switch = '--run' then
  begin
    Cmd := cRun;
  end
  else if Switch = '--fork' then
  begin
    Cmd := cFork;
  end
  else if Switch = '--kill' then
  begin
    Cmd := cKill;
  end
  else if Switch = '--silentkill' then
  begin
    Cmd := cSilentKill;
  end
  else if Switch = '--state' then
  begin
    Cmd := cState;
  end
  else
  begin
    exit;
  end;
  RunUntilSigTerminatedPidFilePath := PidDir;
  Daemon := TLabDaemon.Create(TLabDaemonSettingsProbe, WorkDir, WorkDir,
    WorkDir + 'logs', '.settings', 'lab28b');
  try
    if GetEnvironmentVariable('LAB28B_HANDLERLOG') = '1' then
    begin
      // make the signal-handler logging path effective for sllInfo too
      TLabDaemonLog.Family.Level := TLabDaemonLog.Family.Level + [sllInfo];
    end;
    Daemon.Command(Cmd); // sets ExitCode on failure or state
    result := ExitCode;
  finally
    Daemon.Free;
  end;
end;

function ModeDestroyOnly(const WorkDir: string): integer;
var
  Daemon: TLabDaemon;
  Settings: TLabDaemonSettingsProbe;
begin
  Settings := TLabDaemonSettingsProbe.Create;
  Daemon := TLabDaemon.Create(Settings, WorkDir);
  Daemon.Free;
  WriteLn('PASS destroy-only');
  result := 0;
end;

function ModeIdle(const WaitMode: string): integer;
var
  StartUs, StopUs: Int64;
  Iterations: Int64;
begin
  result := 2;
  if (WaitMode <> 'sync') and (WaitMode <> 'futex') then
  begin
    exit;
  end;
  SynDaemonIntercept(nil);
  WriteLn('READY idle ', WaitMode);
  Flush(Output);
  QueryPerformanceMicroSeconds(StartUs);
  Iterations := 0;
  if WaitMode = 'sync' then
  begin
    while SynDaemonTerminated = 0 do
    begin
      CheckSynchronize(100); // same primitive as RunUntilSigTerminated main thread
      inc(Iterations);
    end;
  end
  else if Assigned(OsWaitOnValue) then
  begin
    OsWaitOnValue(PCardinal(@SynDaemonTerminated), 0, INFINITE);
  end
  else
  begin
    while SynDaemonTerminated = 0 do
    begin
      SleepHiRes(10);
      inc(Iterations);
    end;
  end;
  QueryPerformanceMicroSeconds(StopUs);
  WriteLn(Format('IDLE_EXIT sig=%d wait_us=%d iterations=%d',
    [SynDaemonTerminated, StopUs - StartUs, Iterations]));
  result := 0;
end;

function ModeLogSpin(UseLog: Boolean; const WorkDir: string): integer;
var
  Iteration: Int64;
  LogFamily: TSynLogFamily;
begin
  LogFamily := TLabDaemonLog.Family; // dedicated family, isolated from TSynLog
  LogFamily.DestinationPath := WorkDir;
  LogFamily.PerThreadLog := ptIdentifiedInOneFile;
  // sllExceptionOS included: DoShutDown logs SIGQUIT/SIGABRT at that level,
  // so the QUIT/ABRT trials exercise the in-handler logging path too.
  LogFamily.Level := [sllInfo, sllExceptionOS]; // set last, as documented by SetLog
  if UseLog then
  begin
    SynDaemonIntercept(TLabDaemonLog.DoLog); // same callback as Command(cRun)
  end
  else
  begin
    SynDaemonIntercept(nil);
  end;
  WriteLn('READY logspin ', UseLog);
  Flush(Output);
  Iteration := 0;
  while SynDaemonTerminated = 0 do
  begin
    if UseLog then
    begin
      TLabDaemonLog.DoLog(sllInfo, 'spin %', [Iteration], nil);
    end;
    inc(Iteration);
    if Iteration > 2000000 then
    begin
      SleepHiRes(1); // bound disk usage if the signal is late
    end;
  end;
  WriteLn(Format('LOGSPIN_EXIT sig=%d iterations=%d', [SynDaemonTerminated, Iteration]));
  result := 0;
end;

function Run: integer;
var
  Mode: string;
begin
  result := 2;
  Mode := ParamStr(1);
  try
    if (Mode = 'daemon') and (ParamCount = 4) then
    begin
      result := ModeDaemon(ParamStr(2), ParamStr(3), ParamStr(4));
    end
    else if (Mode = 'destroy-only') and (ParamCount = 2) then
    begin
      result := ModeDestroyOnly(ParamStr(2));
    end
    else if (Mode = 'idle') and (ParamCount = 2) then
    begin
      result := ModeIdle(ParamStr(2));
    end
    else if (Mode = 'logspin') and (ParamCount = 3) then
    begin
      result := ModeLogSpin(ParamStr(2) = 'log', ParamStr(3));
    end
    else
    begin
      exit;
    end;
    if result = 0 then
    begin
      WriteLn('PASS Lab 28B ', Mode);
    end;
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
  begin
    RunNativeSuite(TLabSuite, 'Lab 28B - TSynDaemon lifecycle');
  end
  else
  begin
    ExitCode := Run;
  end;
end.
