unit lab.memory.workload;
{$mode delphi}{$H+}
interface
type
  TMemoryResult=record
    Checksum:QWord;
    Allocations:QWord;
    PeakObjects:Integer;
  end;
function RawWorkload(N,Participants:Integer):TMemoryResult;
function ObjectWorkload(N,Window:Integer):TMemoryResult;
implementation
uses SysUtils,mormot.core.base,mormot.core.threads;
type
  TBlock=record
    Data:Pointer;
    Size:Integer;
  end;
  TPartitionResult=record
    Checksum,Allocations:QWord;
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
    Sum,Allocations:QWord;
begin
  // Disjoint ownership: partition i owns its own slots and result.
  First:=Integer(Int64(FN)*Job div FJobs)+1;
  Count:=Integer(Int64(FN)*(Job+1) div FJobs)-First+1;
  SetLength(Blocks,Count);
  Sum:=0; Allocations:=0;
  try
    for I:=0 to Count-1 do
    begin
      AllocateBlock(Blocks[I],First+I,0); Inc(Allocations);
    end;
    for I:=0 to Count-1 do
    begin
      ID:=First+I;
      CheckBlock(Blocks[I],ID,0); Inc(Sum,ID);
      if not Odd(ID) then ReleaseBlock(Blocks[I]);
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
    for I:=0 to High(Blocks) do ReleaseBlock(Blocks[I]);
  end;
  FResults[Job].Checksum:=Sum;
  FResults[Job].Allocations:=Allocations;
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
      end;
      if Count>Result.PeakObjects then Result.PeakObjects:=Count;
      for I:=0 to Count-1 do
        Inc(Result.Checksum,Items[I].Validate(First+I));
    finally
      for I:=0 to Count-1 do FreeAndNil(Items[I]);
    end;
    Inc(First,Count);
  end;
end;
end.
