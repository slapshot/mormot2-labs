program NativeConcurrentFailures;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, SyncObjs,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  mormot.core.perf, lab.native.runner, lab.negative.suite;

const
  MAX_WORKERS = 8;
  ITERATIONS = 1000;

type
  TWorkerResult = record
    Executed, Injected: Integer;
    Fault: Boolean;
  end;

  TConcurrentFailureTests = class(TSynTestCase)
  private
    FReady, FRelease: TEvent;
    FWorkers, FStarted, FUnexpected: Integer;
    FResults: array[1..MAX_WORKERS] of TWorkerResult;
    procedure Worker(Sender: TObject);
  published
    procedure ConcurrentFailures;
  end;

  TFailureSuite = class(TNegativeSuite)
  published
    procedure FailureContracts;
  end;

procedure TConcurrentFailureTests.Worker(Sender: TObject);
var
  Slot, I, Executed, Injected: Integer;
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
  Injected := 0;
  try
    if FRelease.WaitFor(15000) <> wrSignaled then
      raise Exception.Create('H4_RELEASE_TIMEOUT');
    for I := 1 to ITERATIONS do
    begin
      if I mod 250 = 0 then
      begin
        Check(False, Format('H4_FAIL_%d_%d', [Slot, I]));
        Inc(Injected);
      end
      else
        Check(True);
      Inc(Executed);
    end;
  except
    FResults[Slot].Fault := True;
  end;
  FResults[Slot].Executed := Executed;
  FResults[Slot].Injected := Injected;
end;

procedure TConcurrentFailureTests.ConcurrentFailures;
var
  I, Before, BeforeFailed, Observed, ObservedFailed, Executed, Injected: Integer;
  Ready, Joined, Valid: Boolean;
  Timer: TPrecisionTimer;
  Micros: Int64;
begin
  FWorkers := StrToInt(GetEnvironmentVariable('LAB_H4_WORKERS'));
  if not (FWorkers in [1, 2, 4, 8]) then
    raise Exception.Create('Invalid worker count');
  FStarted := 0;
  FUnexpected := 0;
  FillChar(FResults, SizeOf(FResults), 0);
  Ready := False;
  Joined := False;
  FReady := TEvent.Create(nil, True, False, '');
  try
    FRelease := TEvent.Create(nil, True, False, '');
    try
      Before := Assertions;
      BeforeFailed := AssertionsFailed;
      try
        RunTasks(Worker, FWorkers, 'H4 submit');
        Ready := FReady.WaitFor(5000) = wrSignaled;
      finally
        Timer.Start;
        FRelease.SetEvent;
        try
          WaitTasks('H4 join', 30000);
        finally
          Joined := fOwner.Tasks.WaitFor(INFINITE);
        end;
        Micros := Timer.StopInMicroSec;
      end;
      Observed := Assertions - Before - 2;
      ObservedFailed := AssertionsFailed - BeforeFailed;
    finally
      FreeAndNil(FRelease);
    end;
  finally
    FreeAndNil(FReady);
  end;
  Executed := 0;
  Injected := 0;
  Valid := Ready and Joined and (FStarted = FWorkers) and (FUnexpected = 0);
  for I := 1 to FWorkers do
  begin
    Inc(Executed, FResults[I].Executed);
    Inc(Injected, FResults[I].Injected);
    Valid := Valid and not FResults[I].Fault and
      (FResults[I].Executed = ITERATIONS) and (FResults[I].Injected = 4);
  end;
  WriteLn;
  WriteLn('MT04_RESULT workers=', FWorkers, ' valid=', Ord(Valid),
    ' executed=', Executed, ' injected=', Injected,
    ' observed_checks=', Observed, ' observed_failures=', ObservedFailed,
    ' elapsed_us=', Micros);
  // Invalid stimulus is rejected by the external campaign, not disguised
  // as an extra injected failure. Failure list is audited outside the suite.
end;

procedure TFailureSuite.FailureContracts;
begin
  AddCase(TConcurrentFailureTests);
end;

begin
  RunNativeSuite(TFailureSuite, 'Lab 54H4 - Concurrent failures');
end.
