unit lab.memory.workload;
{$mode delphi}{$H+}
interface
type
  TMemoryResult=record
    Checksum:QWord;
    Allocations:QWord;
    Releases:QWord;
    PeakObjects:Integer;
    LiveObjects:Integer;
    Transfers:Integer;
    Destroyed:Integer;
    WrongThread:Integer;
    Cycles:QWord;
    LiveBlocks:Integer;
    LiveBytes:QWord;
  end;
  TChurnSample = procedure(const Snapshot: TMemoryResult);
function RawWorkload(N,Participants:Integer):TMemoryResult;
function ObjectWorkload(N,Window:Integer):TMemoryResult;
function TransferWorkload(N, Capacity: Integer): TMemoryResult;
function ChurnWorkload(Count, DurationMS: Integer; Sample: TChurnSample = nil;
  MinCycles: Integer = 1): TMemoryResult;
implementation
uses Classes, SysUtils, mormot.core.base, mormot.core.os, mormot.core.threads;
type
  TBlock=record
    Data:Pointer;
    Size:Integer;
  end;
  TPartitionResult=record
    Checksum,Allocations,Releases:QWord;
    Completed:Boolean;
  end;
  TRawBatch=class
  private
    FN,FJobs:Integer;
    FResults:array of TPartitionResult;
    procedure RunJob(Job:Integer);
  public
    constructor Create(N,Jobs:Integer);
    procedure ComputeRange(IndexStart,IndexStop:Integer);
    function Collect:TMemoryResult;
  end;
  TBusinessItem=class
  private
    FID:Integer;
    FPayload:RawUtf8;
  public
    constructor Create(ID:Integer);
    function Validate(ID:Integer):QWord;
  end;
procedure Require(Condition:Boolean;const Msg:string);
begin
  if not Condition then raise Exception.Create(Msg);
end;
function ByteValue(ID:Integer):Byte;
begin
  Result:=Byte(ID mod 251);
end;
function BlockSize(ID,Phase:Integer):Integer;
begin
  Result:=16+((ID*37+Phase*97) mod 1009);
end;
procedure AllocateBlock(var B:TBlock;ID,Phase:Integer);
begin
  B.Size:=BlockSize(ID,Phase);
  GetMem(B.Data,B.Size);
  FillChar(B.Data^,B.Size,ByteValue(ID));
end;
procedure ReleaseBlock(var B:TBlock);
begin
  if B.Data<>nil then
  begin
    FreeMem(B.Data);
    B.Data:=nil;
  end;
end;
procedure CheckBlock(const B:TBlock;ID,Phase:Integer);
begin
  Require(B.Data<>nil,'Missing block');
  Require(B.Size=BlockSize(ID,Phase),'Size mismatch');
  Require((PByte(B.Data)^=ByteValue(ID)) and
    (PByte(PtrUInt(B.Data)+PtrUInt(B.Size-1))^=ByteValue(ID)),'Block corrupted');
end;
constructor TRawBatch.Create(N,Jobs:Integer);
begin
  inherited Create;
  FN:=N; FJobs:=Jobs;
  SetLength(FResults,Jobs);
end;
procedure TRawBatch.RunJob(Job:Integer);
var Blocks:array of TBlock; First,Count,I,ID,Phase:Integer;
    Sum,Allocations,Releases:QWord;
begin
  // Disjoint ownership: partition i owns its own slots and result.
  First:=Integer(Int64(FN)*Job div FJobs)+1;
  Count:=Integer(Int64(FN)*(Job+1) div FJobs)-First+1;
  SetLength(Blocks,Count);
  Sum:=0; Allocations:=0; Releases:=0;
  try
    for I:=0 to Count-1 do
    begin
      AllocateBlock(Blocks[I],First+I,0); Inc(Allocations);
    end;
    for I:=0 to Count-1 do
    begin
      ID:=First+I;
      CheckBlock(Blocks[I],ID,0); Inc(Sum,ID);
      if not Odd(ID) then
      begin
        ReleaseBlock(Blocks[I]);
        Inc(Releases);
      end;
    end;
    // Refill holes with a different size class.
    for I:=0 to Count-1 do
      if Blocks[I].Data=nil then
      begin
        AllocateBlock(Blocks[I],First+I,1); Inc(Allocations);
      end;
    for I:=0 to Count-1 do
    begin
      ID:=First+I;
      if Odd(ID) then Phase:=0 else Phase:=1;
      CheckBlock(Blocks[I],ID,Phase); Inc(Sum,ID);
    end;
  finally
    for I:=0 to High(Blocks) do
      if Blocks[I].Data<>nil then
      begin
        ReleaseBlock(Blocks[I]);
        Inc(Releases);
      end;
  end;
  FResults[Job].Checksum:=Sum;
  FResults[Job].Allocations:=Allocations;
  FResults[Job].Releases:=Releases;
  FResults[Job].Completed:=True;
end;
procedure TRawBatch.ComputeRange(IndexStart,IndexStop:Integer);
var I:Integer;
begin
  for I:=IndexStart to IndexStop do RunJob(I);
end;
function TRawBatch.Collect:TMemoryResult;
var I:Integer;
begin
  Result:=Default(TMemoryResult);
  for I:=0 to High(FResults) do
  begin
    Require(FResults[I].Completed,'Incomplete partition');
    Inc(Result.Checksum,FResults[I].Checksum);
    Inc(Result.Allocations,FResults[I].Allocations);
    Inc(Result.Releases,FResults[I].Releases);
  end;
end;
function RawWorkload(N,Participants:Integer):TMemoryResult;
var B:TRawBatch; Pool:TSynParallelProcess;
begin
  B:=TRawBatch.Create(N,Participants);
  Pool:=nil;
  try
    Pool:=TSynParallelProcess.Create(Participants-1,'lab24-memory');
    Pool.ParallelRunAndWait(B.ComputeRange,Participants);
    Result:=B.Collect;
  finally
    Pool.Free;
    B.Free;
  end;
end;
constructor TBusinessItem.Create(ID:Integer);
begin
  inherited Create;
  FID:=ID;
  SetLength(FPayload,64);
  FillChar(FPayload[1],64,ByteValue(ID));
end;
function TBusinessItem.Validate(ID:Integer):QWord;
var I:Integer;
begin
  Require((FID=ID) and (Length(FPayload)=64),'Object mismatch');
  for I:=1 to Length(FPayload) do
    Require(Ord(FPayload[I])=ByteValue(ID),'Object payload corrupted');
  Result:=QWord(FID);
end;
function ObjectWorkload(N,Window:Integer):TMemoryResult;
var Items:array of TBusinessItem; First,Count,I:Integer;
begin
  Result:=Default(TMemoryResult);
  SetLength(Items,Window);
  First:=1;
  while First<=N do
  begin
    Count:=N-First+1;
    if Count>Window then Count:=Window;
    try
      for I:=0 to Count-1 do
      begin
        Items[I]:=TBusinessItem.Create(First+I);
        Inc(Result.Allocations);
        Inc(Result.LiveObjects);
      end;
      if Result.LiveObjects>Result.PeakObjects then Result.PeakObjects:=Result.LiveObjects;
      for I:=0 to Count-1 do
        Inc(Result.Checksum,Items[I].Validate(First+I));
    finally
      for I:=0 to Count-1 do
        if Items[I]<>nil then
        begin
          FreeAndNil(Items[I]);
          Inc(Result.Releases);
          Dec(Result.LiveObjects);
        end;
    end;
    Inc(First,Count);
  end;
end;

type
  ITransferItem = interface
    function ID: Integer;
  end;
  TTransferSlot = record
    Block: TBlock;
    Payload: RawUtf8;
    Item: ITransferItem;
  end;
  TTransfer = class
  private
    FSlots: array of TTransferSlot;
    FReady, FWritable: TSynEvent;
    FCount, FAllocated: Integer;
    FProducerID, FConsumerID: TThreadID;
    FResult: TMemoryResult;
    procedure Produce;
    procedure Consume;
  public
    constructor Create(Count, Capacity: Integer);
    destructor Destroy; override;
    function Run: TMemoryResult;
  end;
  TTransferItem = class(TInterfacedObject, ITransferItem)
  private
    FOwner: TTransfer; // joined by the owner before it frees any remaining slots
    FID: Integer;
  public
    constructor Create(Owner: TTransfer; Value: Integer);
    destructor Destroy; override;
    function ID: Integer;
  end;
  TTransferThread = class(TThread)
  private
    FWork: TThreadMethod;
  protected
    procedure Execute; override;
  public
    constructor Create(Work: TThreadMethod);
  end;

constructor TTransferItem.Create(Owner: TTransfer; Value: Integer);
begin
  inherited Create;
  FOwner := Owner;
  FID := Value;
end;

destructor TTransferItem.Destroy;
begin
  Inc(FOwner.FResult.Destroyed);
  if GetCurrentThreadID <> FOwner.FConsumerID then
    Inc(FOwner.FResult.WrongThread);
  inherited Destroy;
end;

function TTransferItem.ID: Integer;
begin
  Result := FID;
end;

constructor TTransferThread.Create(Work: TThreadMethod);
begin
  inherited Create(True);
  FWork := Work;
end;

procedure TTransferThread.Execute;
begin
  if not Terminated then
    FWork;
end;

constructor TTransfer.Create(Count, Capacity: Integer);
begin
  inherited Create;
  Require((Count > 0) and (Capacity > 0) and (Capacity <= Count), 'Invalid transfer size');
  FCount := Count;
  SetLength(FSlots, Capacity);
  FReady := TSynEvent.Create;
  FWritable := TSynEvent.Create;
  FWritable.SetEvent;
end;

destructor TTransfer.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FSlots) do
  begin
    ReleaseBlock(FSlots[I].Block);
    FSlots[I].Item := nil;
  end;
  FWritable.Free;
  FReady.Free;
  inherited Destroy;
end;

procedure TTransfer.Produce;
var
  First, Count, I, ID: Integer;
begin
  FProducerID := GetCurrentThreadID;
  First := 1;
  while First <= FCount do
  begin
    Require(FWritable.WaitFor(5000), 'Timed out waiting for consumer');
    Count := FCount - First + 1;
    if Count > Length(FSlots) then
      Count := Length(FSlots);
    for I := 0 to Count - 1 do
    begin
      ID := First + I;
      Require((FSlots[I].Block.Data = nil) and (FSlots[I].Payload = '') and
        (FSlots[I].Item = nil), 'Reusing a slot before release');
      AllocateBlock(FSlots[I].Block, ID, 0);
      Inc(FAllocated);
      SetLength(FSlots[I].Payload, 64);
      FillChar(FSlots[I].Payload[1], 64, ByteValue(ID));
      FSlots[I].Item := TTransferItem.Create(Self, ID);
    end;
    // The slot owns the only managed references when published.
    FReady.SetEvent;
    Inc(First, Count);
  end;
end;

procedure TTransfer.Consume;
var
  First, Count, I, J, ID: Integer;
begin
  FConsumerID := GetCurrentThreadID;
  First := 1;
  while First <= FCount do
  begin
    Require(FReady.WaitFor(5000), 'Timed out waiting for producer');
    Require(FProducerID <> FConsumerID, 'Transfer must cross threads');
    Count := FCount - First + 1;
    if Count > Length(FSlots) then
      Count := Length(FSlots);
    if Count > FResult.PeakObjects then
      FResult.PeakObjects := Count;
    for I := 0 to Count - 1 do
    begin
      ID := First + I;
      CheckBlock(FSlots[I].Block, ID, 0);
      Require((FSlots[I].Item <> nil) and (FSlots[I].Item.ID = ID), 'Wrong interface owner');
      Require(Length(FSlots[I].Payload) = 64, 'Wrong string length');
      for J := 1 to 64 do
        Require(Ord(FSlots[I].Payload[J]) = ByteValue(ID), 'String corrupted');
      ReleaseBlock(FSlots[I].Block);
      Inc(FResult.Releases);
      FSlots[I].Payload := '';
      FSlots[I].Item := nil;
      Inc(FResult.Transfers);
      Inc(FResult.Checksum, ID);
    end;
    FWritable.SetEvent;
    Inc(First, Count);
  end;
end;

function TTransfer.Run: TMemoryResult;
var
  Producer, Consumer: TTransferThread;
begin
  Producer := TTransferThread.Create(Produce);
  Consumer := nil;
  try
    Consumer := TTransferThread.Create(Consume);
    Producer.Start;
    Consumer.Start;
    Producer.WaitFor;
    Consumer.WaitFor;
    if Producer.FatalException is Exception then
      raise Exception.Create('Producer: ' + Exception(Producer.FatalException).Message);
    if Consumer.FatalException is Exception then
      raise Exception.Create('Consumer: ' + Exception(Consumer.FatalException).Message);
    Require((Producer.FatalException = nil) and (Consumer.FatalException = nil), 'Transfer worker failed');
    Result := FResult;
    Result.Allocations := FAllocated;
    Result.LiveObjects := FAllocated - FResult.Destroyed;
  finally
    Consumer.Free;
    Producer.Free;
  end;
end;

function TransferWorkload(N, Capacity: Integer): TMemoryResult;
var
  Transfer: TTransfer;
begin
  Transfer := TTransfer.Create(N, Capacity);
  try
    Result := Transfer.Run;
  finally
    Transfer.Free;
  end;
end;

function ChurnWorkload(Count, DurationMS: Integer; Sample: TChurnSample;
  MinCycles: Integer): TMemoryResult;
var
  Blocks: array of TBlock;
  I, Phase: Integer;
  Started, NowMS, NextSample: Int64;
begin
  Require((Count > 0) and (DurationMS >= 0) and (MinCycles > 0), 'Invalid churn bounds');
  Result := Default(TMemoryResult);
  SetLength(Blocks, Count);
  try
    for I := 0 to High(Blocks) do
    begin
      AllocateBlock(Blocks[I], I + 1, 0);
      Inc(Result.LiveBlocks);
      Inc(Result.Allocations);
      Inc(Result.LiveBytes, Blocks[I].Size);
    end;
    Started := mormot.core.os.GetTickCount64;
    NextSample := Started;
    Phase := 0;
    repeat
      // Refill every slot in place and switch size classes on each cycle.
      for I := 0 to High(Blocks) do
      begin
        CheckBlock(Blocks[I], I + 1, Phase);
        Dec(Result.LiveBytes, Blocks[I].Size);
        ReleaseBlock(Blocks[I]);
        Dec(Result.LiveBlocks);
        Inc(Result.Releases);
        AllocateBlock(Blocks[I], I + 1, 1 - Phase);
        Inc(Result.LiveBlocks);
        Inc(Result.Allocations);
        Inc(Result.LiveBytes, Blocks[I].Size);
        CheckBlock(Blocks[I], I + 1, 1 - Phase);
        Inc(Result.Checksum, I + 1);
      end;
      Phase := 1 - Phase;
      Inc(Result.Cycles);
      NowMS := mormot.core.os.GetTickCount64;
      if Assigned(Sample) and ((NowMS >= NextSample) or
        ((NowMS - Started >= DurationMS) and (Result.Cycles >= QWord(MinCycles)))) then
      begin
        Sample(Result);
        NextSample := NowMS + 10000;
      end;
    until (NowMS - Started >= DurationMS) and (Result.Cycles >= QWord(MinCycles));
  finally
    for I := 0 to High(Blocks) do
      if Blocks[I].Data <> nil then
      begin
        Dec(Result.LiveBytes, Blocks[I].Size);
        ReleaseBlock(Blocks[I]);
        Dec(Result.LiveBlocks);
        Inc(Result.Releases);
      end;
  end;
end;
end.
