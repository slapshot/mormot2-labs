program NativeNegativeRunner;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, SyncObjs,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  lab.native.runner, lab.negative.suite;

type
  EInjectedRunner = class(Exception);

  TRunnerTests = class(TSynTestCase)
  private
    FReady, FRelease: TEvent;
    FWorkerDone: Boolean;
    procedure WaitWorker(Sender: TObject);
    procedure PoolTimeout;
  protected
    procedure MethodSetup; override;
    procedure MethodCleanUp; override;
    procedure CleanUp; override;
  published
    procedure RunnerContract;
  end;

  TRunnerSuite = class(TNegativeSuite)
  published
    procedure NegativeContracts;
  end;

var
  Mode: string;
  SetupCount, BodyCount, MethodCleanUpCount, CleanUpCount: Integer;
  WaitReady, WaitDone: Boolean;

procedure TRunnerTests.MethodSetup;
begin
  inherited MethodSetup;
  Inc(SetupCount);
  if Mode = 'setup' then
    raise EInjectedRunner.Create('F_SETUP');
end;

procedure TRunnerTests.MethodCleanUp;
begin
  Inc(MethodCleanUpCount);
  inherited MethodCleanUp;
  if Mode = 'cleanup' then
    raise EInjectedRunner.Create('F_METHOD_CLEANUP');
end;

procedure TRunnerTests.CleanUp;
begin
  Inc(CleanUpCount);
  FreeAndNil(FRelease);
  FreeAndNil(FReady);
  inherited CleanUp;
end;

procedure TRunnerTests.WaitWorker(Sender: TObject);
begin
  FReady.SetEvent;
  FWorkerDone := FRelease.WaitFor(15000) = wrSignaled;
end;

procedure TRunnerTests.PoolTimeout;
begin
  FWorkerDone := False;
  FReady := TEvent.Create(nil, True, False, '');
  try
    FRelease := TEvent.Create(nil, True, False, '');
    try
      try
        RunTask(WaitWorker, 'F_POOL_SUBMIT');
        WaitReady := FReady.WaitFor(5000) = wrSignaled;
        // The worker cannot finish before the caller releases it.
        WaitTasks('F_POOL_TIMEOUT', 50);
      finally
        FRelease.SetEvent;
        WaitDone := fOwner.Tasks.WaitFor(INFINITE) and FWorkerDone;
      end;
    finally
      FreeAndNil(FRelease);
    end;
  finally
    FreeAndNil(FReady);
  end;
end;

procedure TRunnerTests.RunnerContract;
begin
  Inc(BodyCount);
  if (Mode = 'positive') or (Mode = 'cleanup') then
    Check(True, 'F_POSITIVE')
  else if Mode = 'false' then
    Check(False, 'F_FALSE')
  else if Mode = 'raise' then
    raise EInjectedRunner.Create('F_BODY')
  else if Mode = 'pool-timeout' then
    PoolTimeout
  else if Mode <> 'zero' then
    raise Exception.Create('Invalid runner mode');
end;

procedure TRunnerSuite.NegativeContracts;
begin
  AddCase(TRunnerTests);
end;

begin
  Mode := GetEnvironmentVariable('LAB_NEG_MODE');
  if Mode = 'external-timeout' then
  begin
    WriteLn('F_EXTERNAL_READY');
    Flush(Output);
    SysUtils.Sleep(10000);
    ExitCode := 2;
  end
  else
  begin
    RunNativeSuite(TRunnerSuite, 'Lab 54F - Negative runner');
    WriteLn('F_RESULT mode=', Mode, ' setup=', SetupCount,
      ' body=', BodyCount, ' methodcleanup=', MethodCleanUpCount,
      ' cleanup=', CleanUpCount, ' wait_ready=', Ord(WaitReady),
      ' wait_done=', Ord(WaitDone));
  end;
end.
