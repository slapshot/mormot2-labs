unit lab.daemon.app;
{$mode delphi}{$H+}
// TSynDaemon adapter for Lab 28B.
// Ownership: the daemon owns the runtime and (for both Create overloads)
// the settings instance. TLabDaemonLog is a dedicated TSynLog subclass so
// the lab never mutates the shared TSynLog family configuration.
interface

uses
  Classes,
  SysUtils,
  mormot.core.base,
  mormot.core.text,
  mormot.core.os,
  mormot.core.log,
  mormot.app.daemon,
  lab.daemon.recorder,
  lab.daemon.runtime;

type
  TLabDaemonLog = class(TSynLog);

  TLabDaemonSettings = class(TSynDaemonSettings)
  private
    fRuntimeSlots: integer;
  public
    constructor Create; override;
  published
    property RuntimeSlots: integer read fRuntimeSlots write fRuntimeSlots;
  end;

  // records its own destruction to observe settings ownership
  TLabDaemonSettingsProbe = class(TLabDaemonSettings)
  public
    destructor Destroy; override;
  end;

  TLabLogSpinThread = class(TThread)
  private
    fIterations: Int64;
  protected
    procedure Execute; override;
  public
    property Iterations: Int64 read fIterations;
  end;

  TLabDaemon = class(TSynDaemon)
  private
    fRuntime: TSyntheticRuntime;
    fSpin: TLabLogSpinThread;
  protected
    procedure BeforeCreate(const aWorkFolder: TFileName); override;
  public
    procedure Start; override;
    procedure Stop; override;
    destructor Destroy; override;
    property Runtime: TSyntheticRuntime read fRuntime;
  end;

implementation

{ TLabDaemonSettings }

constructor TLabDaemonSettings.Create;
begin
  inherited Create;
  fRuntimeSlots := 3;
  ServiceName := 'lab28b';
  ServiceDisplayName := 'Lab 28B TSynDaemon lifecycle';
end;

{ TLabDaemonSettingsProbe }

destructor TLabDaemonSettingsProbe.Destroy;
begin
  LabEvents.Mark('SETTINGS_DESTROYED');
  inherited Destroy;
end;

{ TLabLogSpinThread }

procedure TLabLogSpinThread.Execute;
begin
  // tight logging burst (bounded), then throttled until stop:
  // keeps the shared logger hot so a process-directed signal has a
  // realistic chance of interrupting a thread inside TSynLog.
  while not Terminated do
  begin
    TLabDaemonLog.DoLog(sllInfo, 'spin worker %', [fIterations], nil);
    inc(fIterations);
    if (fIterations > 50000) and (fIterations mod 200 = 0) then
    begin
      SleepHiRes(1);
    end;
  end;
end;

{ TLabDaemon }

procedure TLabDaemon.BeforeCreate(const aWorkFolder: TFileName);
begin
  inherited BeforeCreate(aWorkFolder);
  fAfterCreateLog := TLabDaemonLog; // isolated family outside SynTests
end;

procedure TLabDaemon.Start;
var
  slots, fault: PtrInt;
begin
  LabEvents.Mark('DAEMON_START');
  slots := 3;
  if fSettings is TLabDaemonSettings then
  begin
    slots := TLabDaemonSettings(fSettings).RuntimeSlots;
  end;
  fault := StrToInt64Def(GetEnvironmentVariable('LAB28B_FAULT'), -1);
  if GetEnvironmentVariable('LAB28B_LOGSPIN') = '1' then
  begin
    fSpin := TLabLogSpinThread.Create(false);
    LabEvents.Mark('LOGSPIN_STARTED');
  end;
  fRuntime := TSyntheticRuntime.Create(slots);
  try
    fRuntime.Start(fault);
  except
    LabEvents.Mark('DAEMON_START_FAILED');
    FreeAndNil(fRuntime); // Start already released partial resources
    raise;
  end;
  WriteLn('READY Lab 28B');
  Flush(Output);
end;

procedure TLabDaemon.Stop;
begin
  LabEvents.Mark(FormatUtf8('DAEMON_STOP sig=%', [SynDaemonTerminated]));
  if fSpin <> nil then
  begin
    fSpin.Terminate;
    fSpin.WaitFor;
    LabEvents.Mark(FormatUtf8('LOGSPIN_STOPPED iterations=%', [fSpin.Iterations]));
    FreeAndNil(fSpin);
  end;
  if fRuntime <> nil then
  begin
    fRuntime.Stop;
    FreeAndNil(fRuntime);
  end
  else
  begin
    LabEvents.Mark('DAEMON_STOP_NOOP');
  end;
end;

destructor TLabDaemon.Destroy;
begin
  LabEvents.Mark('DAEMON_DESTROY_BEGIN');
  inherited Destroy; // SaveIfNeeded, Stop, settings release
  LabEvents.Mark('DAEMON_DESTROY_END');
end;

end.
