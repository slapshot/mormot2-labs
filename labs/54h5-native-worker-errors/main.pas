program NativeWorkerErrors;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  mormot.core.perf, lab.native.runner, lab.negative.suite;

type
  EInjectedWorker = class(Exception);

  TWorkerErrorTests = class(TSynTestCase)
  private
    FMode: string;
    FReached, FFinalized, FCaught: Boolean;
    procedure Worker(Sender: TObject);
  published
    procedure WorkerError;
  end;

  TWorkerErrorSuite = class(TNegativeSuite)
  published
    procedure ErrorContracts;
  end;

procedure TWorkerErrorTests.Worker(Sender: TObject);
begin
  FReached := True;
  try
    if (FMode = 'forced-check') or (FMode = 'pool-check') then
      Check(False, 'H5_DIRECT')
    else if (FMode = 'forced-caught') or (FMode = 'pool-caught') then
    begin
      try
        raise EInjectedWorker.Create('H5_RAISE');
      except
        on E: EInjectedWorker do
          FCaught := True;
      end;
    end
    else
      raise EInjectedWorker.Create('H5_RAISE');
  finally
    FFinalized := True;
  end;
end;

procedure TWorkerErrorTests.WorkerError;
var
  Timer: TPrecisionTimer;
  Micros: Int64;
begin
  FMode := GetEnvironmentVariable('LAB_NEG_MODE');
  FReached := False;
  FFinalized := False;
  FCaught := False;
  Timer.Start;
  try
    if FMode = 'inline-raise' then
      Run(Worker, Self, 'H5 inline', False, False, False)
    else if (FMode = 'forced-raise') or (FMode = 'forced-caught') or
            (FMode = 'forced-check') then
    begin
      Run(Worker, Self, 'H5 forced', True, False, True);
      try
        RunWait(False, 30, False);
      finally
        fBackgroundRun.RunWait(0, False);
      end;
      // Positive progress assertion ensures a missing exception cannot
      // merely be rejected by the zero-assertion rule of the runner.
      Check(FReached and FFinalized, 'H5 completed worker');
    end
    else if (FMode = 'pool-raise') or (FMode = 'pool-caught') or
            (FMode = 'pool-check') then
    begin
      try
        RunTask(Worker, 'H5 pool');
        WaitTasks('H5 pool join', 30000);
      finally
        fOwner.Tasks.WaitFor(INFINITE);
      end;
    end
    else
      raise Exception.Create('Invalid H5 mode');
    if (FMode = 'forced-caught') or (FMode = 'pool-caught') then
      Check(not FCaught, 'H5_CAUGHT');
  finally
    Micros := Timer.StopInMicroSec;
    WriteLn;
    WriteLn('MT05_RESULT mode=', FMode, ' reached=', Ord(FReached),
      ' finalized=', Ord(FFinalized), ' caught=', Ord(FCaught),
      ' elapsed_us=', Micros);
  end;
end;

procedure TWorkerErrorSuite.ErrorContracts;
begin
  AddCase(TWorkerErrorTests);
end;

begin
  RunNativeSuite(TWorkerErrorSuite, 'Lab 54H5 - Worker errors');
end.
