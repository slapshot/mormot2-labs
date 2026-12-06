unit lab.jobs.pool;

{$mode delphi}{$H+}

interface

uses
  SysUtils, SyncObjs,
  mormot.core.threads,
  lab.jobs.kernel;

type
  TJobState = (jsNew, jsQueued, jsRunning, jsCompleted, jsFailed, jsAborted);
  TJobStats = record
    Accepted, Completed, Failed, Aborted, Released: Integer;
    Outstanding, Peak, Rejected: Integer;
    QueueWaitTotalMs, QueueWaitMaxMs: QWord;
  end;

  TBoundedBatch = class;

  // Il pool possiede il task. Il batch sopravvive a tutti i task.
  TComputeTask = class(TSynThreadTask)
  private
    FBatch: TBoundedBatch;
    FIndex: Integer;
    FFail: Boolean;
  protected
    procedure DoExecute(aCaller: TSynThreadPoolWorkThread); override;
  public
    constructor Create(Batch: TBoundedBatch; Index: Integer; InjectFailure: Boolean);
    destructor Destroy; override;
  end;

  TBoundedBatch = class
  private
    FLock: TCriticalSection;
    FGate: TEvent;
    FPool: TSynThreadTasks;
    FJobs, FIterations, FCapacity: Integer;
    FSkew: Boolean;
    FStates: array of TJobState;
    FQueuedAt: array of QWord;
    FValues: TJobValues;
    FStats: TJobStats;
    procedure MarkRunning(Index: Integer);
    procedure Finish(Index: Integer; State: TJobState; Value: QWord);
    procedure ReleaseJob(Index: Integer);
  public
    constructor Create(Workers, Capacity, Jobs, Iterations: Integer;
      Skew: Boolean; GateOpen: Boolean = True);
    destructor Destroy; override;
    // Falso = limite applicativo raggiunto, nessun task creato.
    // Il produttore decide se riprovare; mai attesa della coda upstream.
    function TrySubmit(Index: Integer; InjectFailure: Boolean = False): Boolean;
    procedure OpenGate;
    function WaitForAll(TimeoutMs: Cardinal): Boolean;
    function Stats: TJobStats;
    function StateOf(Index: Integer): TJobState;
    function Checksum: QWord;
  end;

implementation

constructor TComputeTask.Create(Batch: TBoundedBatch; Index: Integer; InjectFailure: Boolean);
begin
  inherited Create;
  FIndex := Index;
  FFail := InjectFailure;
  FBatch := Batch;
end;

destructor TComputeTask.Destroy;
begin
  // Chiamato per esecuzione normale, errore, rifiuto upstream o abort.
  if FBatch <> nil then
    FBatch.ReleaseJob(FIndex);
  inherited Destroy;
end;

procedure TComputeTask.DoExecute(aCaller: TSynThreadPoolWorkThread);
var
  Value: QWord;
begin
  FBatch.MarkRunning(FIndex);
  try
    if FBatch.FGate.WaitFor(10000) <> wrSignaled then
      raise Exception.Create('Gate di test scaduto');
    if FFail then
      raise Exception.Create('Errore intenzionale del task');
    Value := ComputeJob(FIndex, FBatch.FJobs, FBatch.FIterations, FBatch.FSkew);
    FBatch.Finish(FIndex, jsCompleted, Value);
  except
    on E: Exception do
      // WaitFor del framework non propaga gli errori del task:
      // manteniamo esplicitamente l'esito nel registro applicativo.
      FBatch.Finish(FIndex, jsFailed, 0);
  end;
end;

constructor TBoundedBatch.Create(Workers, Capacity, Jobs, Iterations: Integer;
  Skew: Boolean; GateOpen: Boolean);
begin
  inherited Create;
  if (Workers < 1) or (Workers > 16) or (Capacity < Workers) or
     (Capacity > 256) or (Jobs < 1) or (Jobs > 1024) or
     (Iterations < 1) or (Iterations > 1000000) then
    raise Exception.Create('Configurazione batch non valida');
  FJobs := Jobs;
  FIterations := Iterations;
  FCapacity := Capacity;
  FSkew := Skew;
  SetLength(FStates, Jobs);
  SetLength(FQueuedAt, Jobs);
  SetLength(FValues, Jobs);
  FLock := TCriticalSection.Create;
  FGate := TEvent.Create(nil, True, GateOpen, '');
  FPool := TSynThreadTasks.Create(Workers, 'lab19-jobs');
end;

destructor TBoundedBatch.Destroy;
begin
  // Contratto: il produttore ha smesso di inviare. Il distruttore
  // non corre in parallelo con TrySubmit/WaitForAll. Sblocca i task
  // di test, poi arresta il pool prima di liberare il loro contesto.
  if FGate <> nil then
    FGate.SetEvent;
  FPool.Free;
  FGate.Free;
  FLock.Free;
  inherited Destroy;
end;

function TBoundedBatch.TrySubmit(Index: Integer; InjectFailure: Boolean): Boolean;
var
  Task: TComputeTask;
begin
  if (Index < 0) or (Index >= FJobs) then
    raise Exception.Create('Indice job non valido');
  FLock.Acquire;
  try
    if FStates[Index] <> jsNew then
      raise Exception.Create('Job gia ammesso');
    if FStats.Outstanding >= FCapacity then
    begin
      Inc(FStats.Rejected);
      Exit(False);
    end;
    FStates[Index] := jsQueued;
    FQueuedAt[Index] := SysUtils.GetTickCount64;
    Inc(FStats.Accepted);
    Inc(FStats.Outstanding);
    if FStats.Outstanding > FStats.Peak then
      FStats.Peak := FStats.Outstanding;
  finally
    FLock.Release;
  end;
  // Non tenere il lock durante Add: il distruttore del task puo'
  // richiamare ReleaseJob anche sul thread produttore.
  try
    Task := TComputeTask.Create(Self, Index, InjectFailure);
  except
    ReleaseJob(Index);
    raise;
  end;
  // Add assume ownership anche se restituisce False: niente Free qui.
  if not FPool.Add(Task, False) then
    raise Exception.Create('Rifiuto inatteso dal pool upstream');
  Result := True;
end;

procedure TBoundedBatch.MarkRunning(Index: Integer);
var
  Delay: QWord;
begin
  FLock.Acquire;
  try
    FStates[Index] := jsRunning;
    Delay := SysUtils.GetTickCount64 - FQueuedAt[Index];
    Inc(FStats.QueueWaitTotalMs, Delay);
    if Delay > FStats.QueueWaitMaxMs then
      FStats.QueueWaitMaxMs := Delay;
  finally
    FLock.Release;
  end;
end;

procedure TBoundedBatch.Finish(Index: Integer; State: TJobState; Value: QWord);
begin
  FLock.Acquire;
  try
    FValues[Index] := Value;
    FStates[Index] := State;
    if State = jsCompleted then
      Inc(FStats.Completed)
    else
      Inc(FStats.Failed);
  finally
    FLock.Release;
  end;
end;

procedure TBoundedBatch.ReleaseJob(Index: Integer);
begin
  FLock.Acquire;
  try
    if FStates[Index] in [jsQueued, jsRunning] then
    begin
      FStates[Index] := jsAborted;
      Inc(FStats.Aborted);
    end;
    Dec(FStats.Outstanding);
    Inc(FStats.Released);
  finally
    FLock.Release;
  end;
end;

procedure TBoundedBatch.OpenGate;
begin
  FGate.SetEvent;
end;

function TBoundedBatch.WaitForAll(TimeoutMs: Cardinal): Boolean;
begin
  Result := FPool.WaitFor(TimeoutMs);
end;

function TBoundedBatch.Stats: TJobStats;
begin
  FLock.Acquire;
  try
    Result := FStats;
  finally
    FLock.Release;
  end;
end;

function TBoundedBatch.StateOf(Index: Integer): TJobState;
begin
  FLock.Acquire;
  try
    Result := FStates[Index];
  finally
    FLock.Release;
  end;
end;

function TBoundedBatch.Checksum: QWord;
begin
  FLock.Acquire;
  try
    if (FStats.Outstanding <> 0) or (FStats.Completed <> FJobs) then
      raise Exception.Create('Batch non completato integralmente');
    Result := JobChecksum(FValues);
  finally
    FLock.Release;
  end;
end;

end.
