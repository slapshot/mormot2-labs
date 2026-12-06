unit lab.growth.contracts;
{$mode delphi}{$H+}{$codepage utf8}
interface
type
  TOperation=(opInsert,opAmount,opSensor);
  TMode=(wmOrm,wmBatch,wmRaw);
  TIndexProfile=(ipBase,ipCompound,ipCovering);
  TMutation=record
    ID,SeqNo,Amount:Int64;
    Sensor:Integer;
    LabelText:UTF8String;
  end;
  TMutations=array of TMutation;
  TMetrics=record
    Rows,Chunks:Integer;
    ElapsedUs,CommitUs,MaxCommitUs:Int64;
  end;
const
  OperationNames:array[TOperation] of string=('insert','update-amount','update-sensor');
  ModeNames:array[TMode] of string=('orm','batch','raw-reuse');
  IndexNames:array[TIndexProfile] of string=('base','compound','covering');
function MakeMutations(SeedCount,Count:Integer; Op:TOperation):TMutations;
implementation
function MakeMutations(SeedCount,Count:Integer; Op:TOperation):TMutations;
const Labels:array[0..3] of UTF8String=('camera','caffè','l''ospite','');
var I,Stride:Integer; K:Int64;
begin
  Result:=nil;
  SetLength(Result,Count);
  Stride:=SeedCount div Count;
  for I:=0 to Count-1 do
  begin
    // ID noti, distinti e distribuiti lungo il DB; fixture fuori dal timer.
    if Op=opInsert then K:=Int64(SeedCount)+I+1
    else K:=1+Int64(I)*Stride;
    Result[I].ID:=K; Result[I].SeqNo:=K;
    Result[I].Sensor:=(K-1) mod 128;
    Result[I].Amount:=(K-1) mod 20001-10000;
    Result[I].LabelText:=Labels[(K-1) mod 4];
    if Op=opAmount then Inc(Result[I].Amount,100000);
    if Op=opSensor then Result[I].Sensor:=(Result[I].Sensor+1) mod 128;
  end;
end;
end.
