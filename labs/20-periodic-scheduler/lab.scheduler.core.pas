unit lab.scheduler.core;

{$mode delphi}{$H+}

interface

uses
  SysUtils, SyncObjs,
  mormot.core.base,
  mormot.core.threads;

type
  TSchedulerStats = record
    Requests, TimerTicks, Dispatches, DispatchFailures: Integer;
    Coalesced, Followups, DroppedPending, Rejected: Integer;
    Started, Completed, Failed, Cancelled: Integer;
    Running, PeakRunning: Integer;
    Active, Pending, Stopping: Boolean;
  end;

  TPeriodicScheduler = class;

  TScheduledTask = class(TSynThreadTask)
  private
    FOwner: TPeriodicScheduler;
  protected
    procedure DoExecute(aCaller: TSynThreadPoolWorkThread); override;
  public
    constructor Create(AOwner: TPeriodicScheduler);
  end;

  // Un solo tipo di lavoro ricorrente. Coalescing a un bit:
  // una esecuzione attiva + al massimo una richiesta di recupero.
  // StartTimer/Stop/Destroy appartengono a un unico proprietario.
  TPeriodicScheduler = class
  private
    FLock: TCriticalSection;
    FGate, FCancel: TEvent;
    FPool: TSynThreadTasks;
    FTimer: TSynBackgroundTimer;
    FWorkMs: Cardinal;
    FInjectFirstFailure: Boolean;
    FStats: TSchedulerStats;
    procedure OnTick(Sender: TSynBackgroundTimer; const Msg: RawUtf8);
    function RequestInternal(FromTimer: Boolean): Boolean;
    procedure RunWork;
  public
    constructor Create(WorkMs: Cardinal; GateOpen: Boolean = True;
      InjectFirstFailure: Boolean = False);
    destructor Destroy; override;
    procedure StartTimer(PeriodSeconds: Integer);
    function Request: Boolean;
    procedure OpenGate;
    procedure Stop;
    function Stats: TSchedulerStats;
  end;

implementation

constructor TScheduledTask.Create(AOwner: TPeriodicScheduler);
begin
  inherited Create;
  FOwner := AOwner;
end;

procedure TScheduledTask.DoExecute(aCaller: TSynThreadPoolWorkThread);
begin
  FOwner.RunWork;
end;

constructor TPeriodicScheduler.Create(WorkMs: Cardinal; GateOpen: Boolean;
  InjectFirstFailure: Boolean);
begin
  inherited Create;
  if WorkMs > 10000 then
    raise Exception.Create('Durata lavoro fuori limite');
  FWorkMs := WorkMs;
  FInjectFirstFailure := InjectFirstFailure;
  FLock := TCriticalSection.Create;
  FGate := TEvent.Create(nil, True, GateOpen, '');
  FCancel := TEvent.Create(nil, True, False, '');
  FPool := TSynThreadTasks.Create(1, 'lab20-work');
end;

destructor TPeriodicScheduler.Destroy;
begin
  // Anche in caso di costruzione incompleta: Stop non usa oggetti nil.
  Stop;
  FPool.Free;
  FCancel.Free;
  FGate.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TPeriodicScheduler.StartTimer(PeriodSeconds: Integer);
var
  S: TSchedulerStats;
begin
  // Il proprietario serializza StartTimer e Stop.
  if (PeriodSeconds < 1) or (PeriodSeconds > 10) then
    raise Exception.Create('Periodo non valido');
  S := Stats;
  if (FTimer <> nil) or S.Stopping then
    raise Exception.Create('Timer gia avviato o arrestato');
  FTimer := TSynBackgroundTimer.Create('lab20-timer');
  FTimer.Enable(OnTick, PeriodSeconds);
  if not FTimer.ExecuteNow(OnTick) then
    raise Exception.Create('ExecuteNow non riuscito');
end;

procedure TPeriodicScheduler.OnTick(Sender: TSynBackgroundTimer;
  const Msg: RawUtf8);
begin
  // Nessun calcolo, attesa o FIFO di messaggi nel callback del timer.
  RequestInternal(True);
end;

function TPeriodicScheduler.Request: Boolean;
begin
  Result := RequestInternal(False);
end;

function TPeriodicScheduler.RequestInternal(FromTimer: Boolean): Boolean;
var
  Task: TScheduledTask;
begin
  FLock.Acquire;
  try
    Inc(FStats.Requests);
    if FromTimer then
      Inc(FStats.TimerTicks);
    if FStats.Stopping then
    begin
      Inc(FStats.Rejected);
      Exit(False);
    end;
    if FStats.Active then
    begin
      Inc(FStats.Coalesced);
      FStats.Pending := True;
      Exit(True);
    end;
    FStats.Active := True;
    // Add(False) non attende spazio nella coda. Il task non richiama
    // il batch nel distruttore, quindi il rifiuto non riacquisisce FLock.
    try
      Task := TScheduledTask.Create(Self);
      Result := FPool.Add(Task, False);
    except
      FStats.Active := False;
      Inc(FStats.DispatchFailures);
      raise;
    end;
    if Result then
      Inc(FStats.Dispatches)
    else
    begin
      FStats.Active := False;
      Inc(FStats.DispatchFailures);
    end;
  finally
    FLock.Release;
  end;
end;

procedure TPeriodicScheduler.RunWork;
var
  FirstRun, WasCancelled, WasFailed: Boolean;
begin
  repeat
    FLock.Acquire;
    try
      Inc(FStats.Started);
      FirstRun := FStats.Started = 1;
      Inc(FStats.Running);
      if FStats.Running > FStats.PeakRunning then
        FStats.PeakRunning := FStats.Running;
    finally
      FLock.Release;
    end;

    WasCancelled := False;
    WasFailed := False;
    try
      // Gate solo per rendere deterministici i test. Lavoro simulato
      // cancellabile via evento, non benchmark CPU-bound.
      while FGate.WaitFor(0) <> wrSignaled do
        if FCancel.WaitFor(10) = wrSignaled then
          Break;
      if FCancel.WaitFor(0) = wrSignaled then
        WasCancelled := True
      else if FirstRun and FInjectFirstFailure then
        raise Exception.Create('Errore intenzionale')
      else
        WasCancelled := FCancel.WaitFor(FWorkMs) = wrSignaled;
    except
      on E: Exception do
        WasFailed := True;
    end;

    FLock.Acquire;
    try
      Dec(FStats.Running);
      if WasFailed then
        Inc(FStats.Failed)
      else if WasCancelled then
        Inc(FStats.Cancelled)
      else
        Inc(FStats.Completed);
      if FStats.Stopping or not FStats.Pending then
      begin
        FStats.Active := False;
        Exit;
      end;
      // Un solo recupero, consumato dal worker senza nuova allocazione.
      FStats.Pending := False;
      Inc(FStats.Followups);
    finally
      FLock.Release;
    end;
  until False;
end;

procedure TPeriodicScheduler.OpenGate;
begin
  FGate.SetEvent;
end;

procedure TPeriodicScheduler.Stop;
begin
  if FLock = nil then
    Exit;
  FLock.Acquire;
  try
    FStats.Stopping := True;
    if FStats.Pending then
    begin
      FStats.Pending := False;
      Inc(FStats.DroppedPending);
    end;
    if FCancel <> nil then
      FCancel.SetEvent;
  finally
    FLock.Release;
  end;
  // Disable non e' un join: una callback puo' essere gia nella lista
  // locale del timer. La guardia Stopping la rende innocua.
  if FTimer <> nil then
  begin
    FTimer.Disable(OnTick);
    FreeAndNil(FTimer);
  end;
  // Niente nuovi ingressi; attendiamo il worker prima del contesto.
  if FPool <> nil then
    if not FPool.WaitFor(10000) then
      raise Exception.Create('Timeout drain scheduler');
end;

function TPeriodicScheduler.Stats: TSchedulerStats;
begin
  FLock.Acquire;
  try
    Result := FStats;
  finally
    FLock.Release;
  end;
end;

end.
