program NativeTaskScaling;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  mormot.core.perf, lab.native.runner;

const
  JOBS = 16;
  STEPS = 4000000;
  MODULUS = 997;

type
  TJobResult = record
    Sum: Int64;
    ThreadId: QWord;
    Done, Fault: Boolean;
  end;

  TScalingTests = class(TSynTestCase)
  private
    FStarted, FUnexpected, FActive, FPeak: Integer;
    FResults: array[1..JOBS] of TJobResult;
    procedure Worker(Sender: TObject);
    procedure Measure(Workers, Round: Integer);
  published
    procedure TaskPoolScaling;
  end;

  TScalingSuite = class(TSynTestsLogged)
  published
    procedure ScalingContracts;
  end;

procedure TScalingTests.Worker(Sender: TObject);
var
  Slot, I, Active, Peak: Integer;
  S: Int64;
begin
  Slot := InterlockedIncrement(FStarted);
  if (Slot < 1) or (Slot > JOBS) then
  begin
    InterlockedIncrement(FUnexpected);
    Exit;
  end;
  Active := InterlockedIncrement(FActive);
  try
    repeat
      Peak := InterlockedCompareExchange(FPeak, 0, 0);
      if Active <= Peak then
        Break;
    until InterlockedCompareExchange(FPeak, Active, Peak) = Peak;
    S := 0;
    try
      FResults[Slot].ThreadId := QWord(mormot.core.os.GetCurrentThreadId);
      for I := 0 to STEPS - 1 do
        S := S + (I mod MODULUS);
      FResults[Slot].Sum := S;
      FResults[Slot].Done := True;
    except
      FResults[Slot].Fault := True;
    end;
  finally
    InterlockedDecrement(FActive);
  end;
end;

procedure TScalingTests.Measure(Workers, Round: Integer);
var
  Pool: TSynThreadTasks;
  I, J, Submitted, Distinct, Limit: Integer;
  Joined, Seen: Boolean;
  Timer: TPrecisionTimer;
  Micros, Expected, Remainder: Int64;
begin
  FStarted := 0;
  FUnexpected := 0;
  FActive := 0;
  FPeak := 0;
  FillChar(FResults, SizeOf(FResults), 0);
  Pool := nil;
  if Workers > 0 then
    Pool := TSynThreadTasks.Create(Workers, 'lab54h3');
  try
    Timer.Start;
    if Workers = 0 then
    begin
      for I := 1 to JOBS do
        Worker(Self);
      Submitted := JOBS;
      Joined := True;
    end
    else
    begin
      Submitted := Pool.Add(Self, Worker, JOBS);
      Joined := Pool.WaitFor(60000);
      if not Joined then
        Pool.WaitFor(INFINITE);
    end;
    Micros := Timer.StopInMicroSec;
  finally
    Pool.Free;
  end;
  Remainder := STEPS mod MODULUS;
  Expected := Int64(STEPS div MODULUS) * MODULUS * (MODULUS - 1) div 2 +
    Remainder * (Remainder - 1) div 2;
  CheckEqual(Submitted, JOBS, 'all jobs submitted');
  Check(Joined, 'bounded wait completed');
  CheckEqual(FStarted, JOBS, 'exact job count');
  CheckEqual(FUnexpected, 0, 'no extra slots');
  Check(Micros > 0, 'positive elapsed time');
  Limit := Workers;
  if Limit = 0 then
    Limit := 1;
  Distinct := 0;
  for I := 1 to JOBS do
  begin
    Check(FResults[I].Done and not FResults[I].Fault and
      (FResults[I].ThreadId <> 0), 'job completion and thread identity');
    Check(FResults[I].Sum = Expected, 'closed-form arithmetic oracle');
    Seen := False;
    for J := 1 to I - 1 do
      if FResults[J].ThreadId = FResults[I].ThreadId then
        Seen := True;
    if not Seen then
      Inc(Distinct);
  end;
  CheckEqual(FActive, 0, 'all workers left execution');
  Check((FPeak >= 1) and (FPeak <= Limit), 'peak active jobs within limit');
  Check((Distinct >= FPeak) and (Distinct <= Limit), 'distinct thread count');
  WriteLn('MT03_RESULT round=', Round, ' workers=', Workers,
    ' jobs=', JOBS, ' steps_per_job=', STEPS,
    ' elapsed_us=', Micros, ' expected_sum_per_job=', Expected,
    ' distinct_threads=', Distinct, ' peak_active=', FPeak);
end;

procedure TScalingTests.TaskPoolScaling;
const
  Configs: array[0..5] of Integer = (0, 1, 2, 4, 8, 16);
var
  Round, I: Integer;
begin
  for Round := 1 to 3 do
    for I := 0 to High(Configs) do
      if Odd(Round) then
        Measure(Configs[I], Round)
      else
        Measure(Configs[High(Configs) - I], Round);
end;

procedure TScalingSuite.ScalingContracts;
begin
  AddCase(TScalingTests);
end;

begin
  RunNativeSuite(TScalingSuite, 'Lab 54H3 - Native task pool scaling');
end.
