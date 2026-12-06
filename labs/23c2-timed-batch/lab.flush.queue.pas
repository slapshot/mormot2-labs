unit lab.flush.queue;
{$mode delphi}{$H+}
interface
uses Classes, SyncObjs, mormot.core.threads, lab.flush.contracts;
type
  // Stessa policy bounded per entrambi i contenitori. Lock esterno unico:
  // Count+Push non sono un'operazione atomica della TSynQueue.
  TBoundedQueue = class
  private
    FLock: TCriticalSection;
    FReadable, FWritable: TEvent;
    FNative: TSynQueue;
    FRows: TWriteRows;
    FCapacity, FHead, FTail, FCount: Integer;
    FCancelled: Boolean;
    FStats: TQueueStats;
    procedure UpdateEvents;
  public
    constructor Create(Capacity: Integer; Native: Boolean);
    destructor Destroy; override;
    function Push(const Row: TWriteRow): Boolean;
    function PopUntil(out Row: TWriteRow; DeadlineUs: Int64): TPopResult;
    procedure Cancel;
    function Stats: TQueueStats;
  end;
  TProducer = class(TThread)
  private
    FQueue: TBoundedQueue;
    FFirst,FStride,FTotal,FPaceMs: Integer;
    FFailed: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Queue: TBoundedQueue; First,Stride,Total,PaceMs: Integer);
    property Failed: Boolean read FFailed;
  end;
implementation
uses SysUtils, mormot.core.os;
constructor TBoundedQueue.Create(Capacity: Integer; Native: Boolean);
begin
  inherited Create;
  if Capacity<1 then raise Exception.Create('Invalid capacity');
  FCapacity:=Capacity;
  FLock:=TCriticalSection.Create;
  FReadable:=TEvent.Create(nil,True,False,'');
  FWritable:=TEvent.Create(nil,True,True,'');
  if Native then FNative:=TSynQueue.Create(TypeInfo(TWriteRows))
  else SetLength(FRows,Capacity);
end;
destructor TBoundedQueue.Destroy;
begin
  // Tutti i producer sono gia' terminati.
  FNative.Free;
  FWritable.Free;
  FReadable.Free;
  FLock.Free;
  inherited Destroy;
end;
procedure TBoundedQueue.UpdateEvents;
begin
  if FCancelled or (FCount>0) then FReadable.SetEvent else FReadable.ResetEvent;
  if FCancelled or (FCount<FCapacity) then FWritable.SetEvent else FWritable.ResetEvent;
end;
function TBoundedQueue.Push(const Row: TWriteRow): Boolean;
var R:TWriteRow;
begin
  repeat
    FLock.Acquire;
    try
      if FCancelled then Exit(False);
      if FCount<FCapacity then
      begin
        R:=Row;
        // Timestamp all'ammissione, non alla generazione o al ritorno Push.
        QueryPerformanceMicroSeconds(R.AdmittedUs);
        if FNative<>nil then FNative.Push(R)
        else begin FRows[FTail]:=R; FTail:=(FTail+1) mod FCapacity end;
        Inc(FCount); Inc(FStats.Accepted);
        if FCount>FStats.Peak then FStats.Peak:=FCount;
        UpdateEvents;
        Exit(True);
      end;
      Inc(FStats.ProducerWaits);
    finally FLock.Release end;
    if FWritable.WaitFor(60000)<>wrSignaled then
    begin
      Cancel;
      raise Exception.Create('Producer wait timeout');
    end;
  until False;
end;
function TBoundedQueue.PopUntil(out Row:TWriteRow; DeadlineUs:Int64):TPopResult;
var NowUs,Remaining,Limit:Int64; WaitMs:Cardinal; W:TWaitResult;
begin
  // La deadline limita l'attesa di nuovi record, non il prelievo di quelli
  // gia' disponibili. In overload svuotare il backlog fino al cap del batch.
  // Zero = watchdog idle. Il limite assoluto non si rinnova dopo risvegli.
  Limit:=DeadlineUs;
  if Limit=0 then
  begin
    QueryPerformanceMicroSeconds(NowUs);
    Limit:=NowUs+60000000;
  end;
  repeat
    FLock.Acquire;
    try
      if FCancelled then Exit(prCancelled);
      if FCount>0 then
      begin
        if FNative<>nil then
        begin
          if not FNative.Pop(Row) then raise Exception.Create('Native queue accounting');
        end
        else begin Row:=FRows[FHead]; FHead:=(FHead+1) mod FCapacity end;
        Dec(FCount); Inc(FStats.Taken); UpdateEvents;
        Exit(prRow);
      end;
      QueryPerformanceMicroSeconds(NowUs);
      Remaining:=Limit-NowUs;
      if Remaining<=0 then Exit(prTimeout);
      Inc(FStats.ConsumerWaits);
    finally FLock.Release end;
    WaitMs:=Cardinal((Remaining+999) div 1000);
    W:=FReadable.WaitFor(WaitMs);
    if (W<>wrSignaled) and (W<>wrTimeout) then raise Exception.Create('Consumer wait failed');
  until False;
end;
procedure TBoundedQueue.Cancel;
begin
  FLock.Acquire;
  try FCancelled:=True; UpdateEvents finally FLock.Release end;
end;
function TBoundedQueue.Stats:TQueueStats;
begin
  FLock.Acquire;
  try Result:=FStats finally FLock.Release end;
end;
constructor TProducer.Create(Queue:TBoundedQueue; First,Stride,Total,PaceMs:Integer);
begin
  inherited Create(True);
  FreeOnTerminate:=False;
  FQueue:=Queue; FFirst:=First; FStride:=Stride; FTotal:=Total; FPaceMs:=PaceMs;
end;
procedure TProducer.Execute;
var I:Integer; R:TWriteRow;
begin
  try
    I:=FFirst;
    while I<=FTotal do
    begin
      R:=MakeRow(I);
      if not FQueue.Push(R) then Exit;
      Inc(I,FStride);
      if (FPaceMs>0) and (I<=FTotal) then Sleep(FPaceMs);
    end;
  except
    FFailed:=True;
    FQueue.Cancel;
  end;
end;
end.
