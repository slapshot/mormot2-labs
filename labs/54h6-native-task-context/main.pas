program NativeTaskContext;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, SyncObjs,
  mormot.core.os, mormot.core.test, mormot.core.threads,
  lab.native.runner, lab.negative.suite;

type
  TTaskContextTests = class(TSynTestCase)
  private
    FReady, FRelease: TEvent;
    FStarted, FCompleted, FFaults: Integer;
    FReadyReached: Boolean;
    FFirstPoolThread, FFreshPoolThread: QWord;
    procedure LateFailure(const Marker: string);
    procedure LateForced(Sender: TObject);
    procedure LatePool(Sender: TObject);
    procedure FreshForced(Sender: TObject);
    procedure FreshPool(Sender: TObject);
    procedure JoinWorkers;
  protected
    procedure Setup; override;
    procedure CleanUp; override;
  published
    procedure _AFirstSchedule;
    procedure _BReleaseAndReuse;
  end;

  TTaskContextSuite = class(TNegativeSuite)
  published
    procedure ContextContracts;
  end;

procedure TTaskContextTests.Setup;
begin
  inherited Setup;
  FReady := TEvent.Create(nil, True, False, '');
  try
    FRelease := TEvent.Create(nil, True, False, '');
  except
    FreeAndNil(FReady);
    raise;
  end;
end;

procedure TTaskContextTests.CleanUp;
begin
  FreeAndNil(FRelease);
  FreeAndNil(FReady);
  inherited CleanUp;
end;

procedure TTaskContextTests.LateFailure(const Marker: string);
begin
  if InterlockedIncrement(FStarted) = 2 then
    FReady.SetEvent;
  try
    if FRelease.WaitFor(15000) = wrSignaled then
      Check(False, Marker)
    else
      InterlockedIncrement(FFaults);
  finally
    InterlockedIncrement(FCompleted);
  end;
end;

procedure TTaskContextTests.LateForced(Sender: TObject);
begin
  LateFailure('H6_LATE_FORCED');
end;

procedure TTaskContextTests.LatePool(Sender: TObject);
begin
  FFirstPoolThread := QWord(mormot.core.os.GetCurrentThreadId);
  LateFailure('H6_LATE_POOL');
end;

procedure TTaskContextTests.FreshForced(Sender: TObject);
begin
  try
    Check(False, 'H6_FRESH_FORCED');
  finally
    InterlockedIncrement(FCompleted);
  end;
end;

procedure TTaskContextTests.FreshPool(Sender: TObject);
begin
  FFreshPoolThread := QWord(mormot.core.os.GetCurrentThreadId);
  try
    Check(False, 'H6_FRESH_POOL');
  finally
    InterlockedIncrement(FCompleted);
  end;
end;

procedure TTaskContextTests.JoinWorkers;
begin
  try
    RunWait(False, 30, False);
    WaitTasks('H6 join', 30000);
  finally
    fBackgroundRun.RunWait(0, False);
    fOwner.Tasks.WaitFor(INFINITE);
  end;
end;

procedure TTaskContextTests._AFirstSchedule;
begin
  Run(LateForced, Self, 'H6 late forced', True, False, True);
  RunTask(LatePool, 'H6 late pool');
  FReadyReached := FReady.WaitFor(5000) = wrSignaled;
  Check(FReadyReached, 'both late workers reached barrier');
  if not FReadyReached then
    FRelease.SetEvent;
  // Intentionally return before the workers finish. B releases them.
end;

procedure TTaskContextTests._BReleaseAndReuse;
var
  Valid: Boolean;
begin
  FRelease.SetEvent;
  JoinWorkers;
  CheckEqual(FCompleted, 2, 'late workers joined');
  Check(False, 'H6_CALLER_B');
  Run(FreshForced, Self, 'H6 fresh forced', True, False, True);
  RunTask(FreshPool, 'H6 fresh pool');
  JoinWorkers;
  CheckEqual(FCompleted, 4, 'fresh workers joined');
  Valid := FReadyReached and (FStarted = 2) and (FCompleted = 4) and
    (FFaults = 0) and (FFirstPoolThread <> 0) and (FFreshPoolThread <> 0);
  WriteLn;
  WriteLn('MT06_RESULT valid=', Ord(Valid), ' completed=', FCompleted,
    ' pool_reused=', Ord(FFirstPoolThread = FFreshPoolThread),
    ' first_pool_thread=', FFirstPoolThread, ' fresh_pool_thread=', FFreshPoolThread);
end;

procedure TTaskContextSuite.ContextContracts;
begin
  AddCase(TTaskContextTests);
end;

begin
  RunNativeSuite(TTaskContextSuite, 'Lab 54H6 - Scheduled task context');
end.
