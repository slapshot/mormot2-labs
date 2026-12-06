unit lab.writer.queue;
{$mode delphi}{$H+}
interface
uses Classes, SyncObjs, lab.writer.contracts;
type
  // Ring preallocato. Eventi manual-reset sotto il lock dei predicati.
  TBoundedQueue = class
  private
    FLock: TCriticalSection;
    FReadable,FWritable: TEvent;
    FRows:TWriteRows;
    FHead,FTail,FCount:Integer;
    FCancelled:Boolean;
    FStats:TQueueStats;
    procedure UpdateEvents;
  public
    constructor Create(Capacity:Integer);
    destructor Destroy; override;
    function Push(const Row:TWriteRow):Boolean;
    function Pop(out Row:TWriteRow):Boolean;
    procedure Cancel;
    function Stats:TQueueStats;
  end;
  // Il coordinatore possiede il thread; queue valida fino al join.
  TProducer = class(TThread)
  private
    FQueue:TBoundedQueue;
    FFirst,FStride,FTotal:Integer;
    FFailed:Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Queue:TBoundedQueue; First,Stride,Total:Integer);
    property Failed:Boolean read FFailed;
  end;
implementation
uses SysUtils;
constructor TBoundedQueue.Create(Capacity:Integer);
begin
  inherited Create;
  if Capacity<1 then raise Exception.Create('Invalid capacity');
  FLock:=TCriticalSection.Create;
  FReadable:=TEvent.Create(nil,True,False,'');
  FWritable:=TEvent.Create(nil,True,True,'');
  SetLength(FRows,Capacity);
end;
destructor TBoundedQueue.Destroy;
begin
  // Precondizione: tutti i partecipanti hanno terminato.
  FWritable.Free;
  FReadable.Free;
  FLock.Free;
  inherited Destroy;
end;
procedure TBoundedQueue.UpdateEvents;
begin
  if FCancelled or (FCount>0) then FReadable.SetEvent else FReadable.ResetEvent;
  if FCancelled or (FCount<Length(FRows)) then FWritable.SetEvent else FWritable.ResetEvent;
end;
function TBoundedQueue.Push(const Row:TWriteRow):Boolean;
begin
  repeat
    FLock.Acquire;
    try
      if FCancelled then Exit(False);
      if FCount<Length(FRows) then
      begin
        FRows[FTail]:=Row;
        FTail:=(FTail+1) mod Length(FRows);
        Inc(FCount);
        Inc(FStats.Accepted);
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
function TBoundedQueue.Pop(out Row:TWriteRow):Boolean;
begin
  repeat
    FLock.Acquire;
    try
      if FCancelled then Exit(False);
      if FCount>0 then
      begin
        Row:=FRows[FHead];
        FHead:=(FHead+1) mod Length(FRows);
        Dec(FCount);
        Inc(FStats.Taken);
        UpdateEvents;
        Exit(True);
      end;
      Inc(FStats.ConsumerWaits);
    finally FLock.Release end;
    if FReadable.WaitFor(60000)<>wrSignaled then
    begin
      Cancel;
      raise Exception.Create('Consumer wait timeout');
    end;
  until False;
end;
procedure TBoundedQueue.Cancel;
begin
  FLock.Acquire;
  try
    FCancelled:=True;
    UpdateEvents;
  finally FLock.Release end;
end;
function TBoundedQueue.Stats:TQueueStats;
begin
  FLock.Acquire;
  try Result:=FStats finally FLock.Release end;
end;
constructor TProducer.Create(Queue:TBoundedQueue; First,Stride,Total:Integer);
begin
  inherited Create(True);
  FreeOnTerminate:=False;
  FQueue:=Queue;
  FFirst:=First;
  FStride:=Stride;
  FTotal:=Total;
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
    end;
  except
    FFailed:=True;
    FQueue.Cancel;
  end;
end;
end.
