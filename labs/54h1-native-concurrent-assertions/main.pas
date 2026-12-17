program NativeConcurrentAssertions;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, SyncObjs,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  mormot.core.perf, lab.native.runner;

const
  MAX_WORKERS = 8;
  ITERATIONS = 100000;

type
  TWorkerResult = record
    Executed: Integer;
    Sum: Int64;
    Fault: Boolean;
  end;

  TConcurrentTests = class(TSynTestCase)
  private
    FReady, FRelease: TEvent;
    FWorkers, FStarted, FUnexpected: Integer;
    FDirect: Boolean;
    FResults: array[1..MAX_WORKERS] of TWorkerResult;
    procedure Worker(Sender: TObject);
    procedure Probe(Workers: Integer; Direct: Boolean; Trial: Integer);
  published
    procedure SingleWorkerControl;
    procedure AggregateOnCaller;
    procedure SharedAssertionCharacterization;
  end;

  TConcurrentSuite = class(TSynTestsLogged)
  published
    procedure ConcurrentContracts;
  end;

var
  Strict: Boolean;

procedure TConcurrentTests.Worker(Sender: TObject);
var
  Slot, I, Executed: Integer;
  Sum: Int64;
begin
  Slot := InterlockedIncrement(FStarted);
  if (Slot < 1) or (Slot > FWorkers) then
  begin
    InterlockedIncrement(FUnexpected);
    Exit;
  end;
  if Slot = FWorkers then
    FReady.SetEvent;
  Executed := 0;
  Sum := 0;
  try
    if FRelease.WaitFor(15000) <> wrSignaled then
      raise Exception.Create('Worker release timeout');
    for I := 1 to ITERATIONS do
    begin
      if FDirect then
        Check(True); // diagnostic: exercise the shared framework counter
      Inc(Executed);
      Sum := Sum + I;
    end;
  except
    FResults[Slot].Fault := True;
  end;
  FResults[Slot].Executed := Executed;
  FResults[Slot].Sum := Sum;
end;

procedure TConcurrentTests.Probe(Workers: Integer; Direct: Boolean;
  Trial: Integer);
var
  Before, Observed, Expected, I, Executed: Integer;
  AllReady: Boolean;
  ExpectedSum, Micros: Int64;
  Outcome: string;
  Timer: TPrecisionTimer;
begin
  FWorkers := Workers;
  FDirect := Direct;
  FStarted := 0;
  FUnexpected := 0;
  FillChar(FResults, SizeOf(FResults), 0);
  AllReady := False;
  FReady := TEvent.Create(nil, True, False, '');
  try
    FRelease := TEvent.Create(nil, True, False, '');
    try
      Before := Assertions;
      try
        // Release only after RunTasks makes its submission assertion.
        RunTasks(Worker, Workers, 'submit concurrent count probe');
        AllReady := FReady.WaitFor(5000) = wrSignaled;
      finally
        Timer.Start;
        FRelease.SetEvent;
        try
          WaitTasks('join concurrent count probe', 30000);
        finally
          // Even if the bounded gate failed, never release live worker state.
          fOwner.Tasks.WaitFor(INFINITE);
        end;
        Micros := Timer.StopInMicroSec;
      end;
      // RunTasks and WaitTasks each add exactly one assertion at this pin.
      Observed := Assertions - Before - 2;
    finally
      FreeAndNil(FRelease);
    end;
  finally
    FreeAndNil(FReady);
  end;

  Expected := Workers * ITERATIONS;
  ExpectedSum := Int64(ITERATIONS) * (ITERATIONS + 1) div 2;
  Executed := 0;
  Check(AllReady, 'all workers reached release barrier');
  CheckEqual(FStarted, Workers, 'exact worker count');
  CheckEqual(FUnexpected, 0, 'no excess worker slots');
  for I := 1 to Workers do
  begin
    Check(not FResults[I].Fault, 'worker completed without exception');
    CheckEqual(FResults[I].Executed, ITERATIONS, 'independent local count');
    Check(FResults[I].Sum = ExpectedSum, 'independent arithmetic oracle');
    Inc(Executed, FResults[I].Executed);
  end;
  CheckEqual(Executed, Expected, 'all scheduled iterations completed');
  if not Direct then
  begin
    Outcome := 'CALLER_AGGREGATION';
    CheckEqual(Observed, 0, 'workers made no framework assertions');
  end
  else
  begin
    if Observed = Expected then
      Outcome := 'EXACT'
    else if (Observed > 0) and (Observed < Expected) then
      Outcome := 'LOST_INCREMENTS'
    else
      Outcome := 'UNEXPECTED';
    if Strict or (Workers = 1) then
      CheckEqual(Observed, Expected, 'framework count must be exact')
    else
      Check((Observed > 0) and (Observed <= Expected),
        'characterization: no impossible count');
  end;
  WriteLn('MT01_RESULT direct=', Ord(Direct), ' workers=', Workers,
    ' trial=', Trial, ' ready=', Ord(AllReady), ' executed=', Executed,
    ' expected_checks=', Expected * Ord(Direct), ' observed_checks=', Observed,
    ' elapsed_us=', Micros, ' strict=', Ord(Strict), ' outcome=', Outcome);
end;

procedure TConcurrentTests.SingleWorkerControl;
begin
  Probe(1, True, 1);
end;

procedure TConcurrentTests.AggregateOnCaller;
begin
  Probe(8, False, 1);
end;

procedure TConcurrentTests.SharedAssertionCharacterization;
var
  Trial, Workers: Integer;
begin
  for Trial := 1 to 3 do
  begin
    Workers := 2;
    while Workers <= MAX_WORKERS do
    begin
      Probe(Workers, True, Trial);
      Workers := Workers * 2;
    end;
  end;
end;

procedure TConcurrentSuite.ConcurrentContracts;
begin
  AddCase(TConcurrentTests);
end;

begin
  Strict := GetEnvironmentVariable('LAB_MT01_STRICT') = '1';
  RunNativeSuite(TConcurrentSuite, 'Lab 54H1 - Native concurrent assertions');
end.
