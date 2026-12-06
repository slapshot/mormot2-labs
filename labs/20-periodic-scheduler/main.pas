program Lab20PeriodicScheduler;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils,
  mormot.core.test,
  lab.native.runner,
  lab.scheduler.core;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    raise Exception.Create(Msg);
end;

procedure WaitStarted(Scheduler: TPeriodicScheduler; Count: Integer);
var
  Deadline: QWord;
  S: TSchedulerStats;
begin
  Deadline := SysUtils.GetTickCount64 + 5000;
  repeat
    S := Scheduler.Stats;
    if S.Started >= Count then
      Exit;
    Sleep(5);
  until SysUtils.GetTickCount64 >= Deadline;
  raise Exception.Create('Timeout avvio lavoro');
end;

procedure WaitIdle(Scheduler: TPeriodicScheduler);
var
  Deadline: QWord;
  S: TSchedulerStats;
begin
  Deadline := SysUtils.GetTickCount64 + 5000;
  repeat
    S := Scheduler.Stats;
    if not S.Active then
      Exit;
    Sleep(5);
  until SysUtils.GetTickCount64 >= Deadline;
  raise Exception.Create('Timeout attesa idle');
end;

procedure CheckFinal(const S: TSchedulerStats);
begin
  Require(S.Stopping and not S.Active and not S.Pending and
    (S.Running = 0) and (S.PeakRunning <= 1), 'Stato finale non valido');
  Require(S.Started = S.Completed + S.Failed + S.Cancelled,
    'Contabilita esiti errata');
  Require(S.Started = S.Dispatches + S.Followups, 'Contabilita avvii errata');
  Require(S.Requests = S.Dispatches + S.DispatchFailures +
    S.Coalesced + S.Rejected, 'Contabilita richieste errata');
  Require(S.Coalesced >= S.Followups + S.DroppedPending,
    'Contabilita coalescing errata');
end;

type
  TWorkTests = class(TSynTestCase)
  private
    procedure Require(Condition: Boolean; const Msg: string);
  published
    procedure Lifecycle;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TWorkTests.Require(Condition: Boolean; const Msg: string);
begin
  if not Check(Condition,Msg) then raise Exception.Create(Msg);
end;

procedure TWorkTests.Lifecycle;
var
  Scheduler: TPeriodicScheduler;
  S, Before: TSchedulerStats;
  I: Integer;
begin
  // Saturazione deterministica, errore e recupero. Nessuna dipendenza
  // dalla velocita della macchina per la finestra di sovrapposizione.
  Scheduler := TPeriodicScheduler.Create(1, False, True);
  try
    Require(Scheduler.Request, 'Prima ammissione fallita');
    WaitStarted(Scheduler, 1);
    for I := 1 to 10 do
      Require(Scheduler.Request, 'Coalescing fallito');
    S := Scheduler.Stats;
    Require(S.Pending and (S.Coalesced = 10) and (S.Dispatches = 1) and
      (S.Started = 1), 'Limite coalescing violato');
    Scheduler.OpenGate;
    WaitIdle(Scheduler);
    S := Scheduler.Stats;
    Require((S.Started = 2) and (S.Completed = 1) and (S.Failed = 1) and
      (S.Followups = 1), 'Recupero dopo errore non riuscito');
    Scheduler.Stop;
    Require(not Scheduler.Request, 'Ingresso dopo Stop');
    Scheduler.Stop;
    S := Scheduler.Stats;
    Require(S.Rejected = 1, 'Rifiuto non registrato');
    CheckFinal(S);
  finally
    Scheduler.Free;
  end;

  Scheduler := TPeriodicScheduler.Create(10000, False);
  try
    Require(Scheduler.Request, 'Ammissione cancellazione');
    WaitStarted(Scheduler, 1);
    Require(Scheduler.Request, 'Pending cancellazione');
    Scheduler.Stop;
    S := Scheduler.Stats;
    Require((S.Cancelled = 1) and (S.DroppedPending = 1) and
      (S.Followups = 0), 'Cancellazione non riuscita');
    CheckFinal(S);
  finally
    Scheduler.Free;
  end;

  // Verifica effettiva del timer: ExecuteNow e almeno un tick periodico.
  Scheduler := TPeriodicScheduler.Create(10);
  try
    Scheduler.StartTimer(1);
    WaitStarted(Scheduler, 2);
    Scheduler.Stop;
    Before := Scheduler.Stats;
    Sleep(1100);
    S := Scheduler.Stats;
    Require((S.TimerTicks >= 2) and (S.TimerTicks = Before.TimerTicks) and
      (S.Requests = Before.Requests), 'Callback dopo stop o timer non periodico');
    CheckFinal(S);
  finally
    Scheduler.Free;
  end;

end;

procedure TLabSuite.Behaviors;
begin AddCase(TWorkTests) end;

function Usage: Integer;
begin
  WriteLn('Uso: 20-periodic-scheduler [periodo_s lavoro_ms durata_s]');
  Result := 2;
end;

function Run: Integer;
var
  Period, Work, Duration: Integer;
  Scheduler: TPeriodicScheduler;
  S: TSchedulerStats;
  Started, StopStarted, StopElapsed: QWord;
begin
  if ParamCount <> 3 then
    Exit(Usage);
  if not TryStrToInt(ParamStr(1), Period) or
     not TryStrToInt(ParamStr(2), Work) or
     not TryStrToInt(ParamStr(3), Duration) then
    Exit(Usage);
  if (Period < 1) or (Period > 10) or (Work < 1) or (Work > 10000) or
     (Duration < 3) or (Duration > 30) then
    Exit(Usage);
  Scheduler := TPeriodicScheduler.Create(Work);
  try
    Started := SysUtils.GetTickCount64;
    Scheduler.StartTimer(Period);
    Sleep(Duration * 1000);
    StopStarted := SysUtils.GetTickCount64;
    Scheduler.Stop;
    StopElapsed := SysUtils.GetTickCount64 - StopStarted;
    S := Scheduler.Stats;
    CheckFinal(S);
    Require((S.TimerTicks > 0) and (S.DispatchFailures = 0) and (S.Failed = 0),
      'Esperimento non valido');
    WriteLn('RESULT period_s=', Period, ' work_ms=', Work,
      ' duration_s=', Duration, ' elapsed_ms=', SysUtils.GetTickCount64 - Started,
      ' stop_ms=', StopElapsed, ' requests=', S.Requests,
      ' ticks=', S.TimerTicks, ' dispatches=', S.Dispatches,
      ' dispatch_failures=', S.DispatchFailures, ' coalesced=', S.Coalesced,
      ' followups=', S.Followups, ' dropped_pending=', S.DroppedPending,
      ' rejected=', S.Rejected, ' started=', S.Started,
      ' completed=', S.Completed, ' failed=', S.Failed,
      ' cancelled=', S.Cancelled, ' peak_running=', S.PeakRunning);
  finally
    Scheduler.Free;
  end;
  Result := 0;
end;

begin
  if ParamCount = 0 then
    RunNativeSuite(TLabSuite, 'Lab 20 - native regression')
  else ExitCode := Run;
end.
