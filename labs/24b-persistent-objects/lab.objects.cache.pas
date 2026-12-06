unit lab.objects.cache;
{$mode delphi}{$H+}
interface
uses lab.objects.domain,lab.objects.contracts;
type
  TIdentityMap=class
  private
    FRepo:IItemRepository;
    FSlots:array of TBusinessItem;
    FCount,FPeak,FHits,FMisses,FRanges,FEvictions:Integer;
    function Slot(ID:Integer):Integer;
    function Find(ID:Integer):TBusinessItem;
    procedure Install(const Data:TItemData);
    procedure Guard(ID:Integer);
  public
    constructor Create(const Repo:IItemRepository;Capacity:Integer);
    destructor Destroy;override;
    function Read(ID:Integer):TItemData;
    procedure SetAmount(ID:Integer;Value:Int64);
    procedure Preload(First,Count:Integer);
    procedure Flush;
    function DirtyCount:Integer;
    function SameResident(ID:Integer):Boolean;
    property Peak:Integer read FPeak;
    property Hits:Integer read FHits;
    property Misses:Integer read FMisses;
    property Ranges:Integer read FRanges;
    property Evictions:Integer read FEvictions;
  end;
implementation
uses SysUtils;
constructor TIdentityMap.Create(const Repo:IItemRepository;Capacity:Integer);
begin
  inherited Create;
  Require((Repo<>nil) and (Capacity>0),'Invalid cache');
  FRepo:=Repo;
  SetLength(FSlots,Capacity);
end;
destructor TIdentityMap.Destroy;
var I:Integer;
begin
  // No hidden I/O in destructor. Explicit Flush is the caller's decision.
  for I:=0 to High(FSlots) do FSlots[I].Free;
  FRepo:=nil;
  inherited Destroy;
end;
function TIdentityMap.Slot(ID:Integer):Integer;
begin
  Require(ID>0,'Invalid ID');
  Result:=(ID-1) mod Length(FSlots);
end;
procedure TIdentityMap.Guard(ID:Integer);
var O:TBusinessItem; D:TItemData;
begin
  O:=FSlots[Slot(ID)];
  if O<>nil then
  begin
    D:=O.Snapshot;
    Require((D.ID=ID) or not O.Dirty,'Dirty eviction blocked');
  end;
end;
procedure TIdentityMap.Install(const Data:TItemData);
var I:Integer; D:TItemData;
begin
  Guard(Data.ID);
  I:=Slot(Data.ID);
  if FSlots[I]<>nil then
  begin
    D:=FSlots[I].Snapshot;
    if D.ID=Data.ID then Exit; // preserve identity and pending edits
    FreeAndNil(FSlots[I]);
    Dec(FCount); Inc(FEvictions);
  end;
  FSlots[I]:=TBusinessItem.Create(Data);
  Inc(FCount);
  if FCount>FPeak then FPeak:=FCount;
end;
function TIdentityMap.Find(ID:Integer):TBusinessItem;
var I:Integer; D:TItemData;
begin
  I:=Slot(ID);
  Result:=FSlots[I];
  if Result<>nil then
  begin
    D:=Result.Snapshot;
    if D.ID=ID then begin Inc(FHits); Exit end;
  end;
  Guard(ID);
  Inc(FMisses);
  D:=FRepo.Load(ID);
  Require(D.ID=ID,'Repository identity mismatch');
  Install(D);
  Result:=FSlots[I];
end;
function TIdentityMap.Read(ID:Integer):TItemData;
begin Result:=Find(ID).Snapshot end;
procedure TIdentityMap.SetAmount(ID:Integer;Value:Int64);
begin Find(ID).SetAmount(Value) end;
procedure TIdentityMap.Preload(First,Count:Integer);
var I:Integer; Data:TItemDataArray;
begin
  Require((First>0) and (Count>0) and (Count<=Length(FSlots)) and
    (First<=High(Integer)-Count+1),'Invalid preload range');
  for I:=0 to Count-1 do Guard(First+I);
  Data:=FRepo.LoadRange(First,Count);
  Inc(FRanges);
  Require(Length(Data)=Count,'Incomplete range');
  for I:=0 to Count-1 do Require(Data[I].ID=First+I,'Range identity mismatch');
  for I:=0 to Count-1 do Install(Data[I]);
end;
function TIdentityMap.DirtyCount:Integer;
var I:Integer;
begin
  Result:=0;
  for I:=0 to High(FSlots) do
    if (FSlots[I]<>nil) and FSlots[I].Dirty then Inc(Result);
end;
procedure TIdentityMap.Flush;
var I,J:Integer; Data:TItemDataArray;
begin
  SetLength(Data,DirtyCount);
  if Length(Data)=0 then Exit;
  J:=0;
  for I:=0 to High(FSlots) do
    if (FSlots[I]<>nil) and FSlots[I].Dirty then
    begin Data[J]:=FSlots[I].Snapshot; Inc(J) end;
  FRepo.SaveChanges(Data);
  for I:=0 to High(FSlots) do
    if (FSlots[I]<>nil) and FSlots[I].Dirty then FSlots[I].MarkClean;
end;
function TIdentityMap.SameResident(ID:Integer):Boolean;
var A,B:TBusinessItem;
begin
  A:=Find(ID); B:=Find(ID);
  Result:=(A=B);
end;
end.
