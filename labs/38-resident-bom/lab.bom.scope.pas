unit lab.bom.scope;
{$mode delphi}{$H+}
interface
uses lab.bom.domain,lab.bom.repository;
type
  // Identity Map + Unit of Work di uno scope confinato a un writer.
  // Capacita' a numero di oggetti, non budget RSS. Nessun puntatore esposto.
  // Scansione lineare intenzionale per la fixture piccola: Lab30B per hash.
  TMonitorScope=class
  private
    FStore:IMonitorStore;
    FItems:array of TMonitorAggregate;
    FPoisoned:Boolean;
    procedure Guard;
    procedure Clear;
    function Find(ID:Int64):TMonitorAggregate;
  public
    constructor Create(const Store:IMonitorStore; Capacity:Integer);
    destructor Destroy;override;
    function Read(ID:Int64):TMonitorSnapshot;
    procedure Stage(ID:Int64; Target:TMonitorHealth);
    procedure Evict(ID:Int64);
    procedure Abort;
    function Commit:TCommitOutcome;
    function DirtyCount:Integer;
    function SameResident(ID:Int64):Boolean;
  end;
implementation
constructor TMonitorScope.Create(const Store:IMonitorStore; Capacity:Integer);
begin
  inherited Create;
  Require((Store<>nil) and (Capacity>0),'Invalid scope');
  FStore:=Store; SetLength(FItems,Capacity);
end;
destructor TMonitorScope.Destroy;
begin
  Clear; FStore:=nil; inherited Destroy;
end;
procedure TMonitorScope.Guard;
begin Require(not FPoisoned,'Scope invalidated by uncertain commit') end;
procedure TMonitorScope.Clear;
var I:Integer;
begin
  for I:=0 to High(FItems) do
  begin FItems[I].Free; FItems[I]:=nil end;
end;
function TMonitorScope.Find(ID:Int64):TMonitorAggregate;
var I,FreeSlot:Integer; D:TMonitorSnapshot;
begin
  Guard; Require(ID>0,'Invalid ID'); FreeSlot:=-1;
  for I:=0 to High(FItems) do
    if FItems[I]=nil then FreeSlot:=I
    else begin
      D:=FItems[I].Committed;
      if D.ID=ID then begin Result:=FItems[I]; Exit end;
    end;
  Require(FreeSlot>=0,'Scope capacity reached');
  D:=FStore.Load(ID);
  Require(D.ID=ID,'Repository identity mismatch');
  Result:=TMonitorAggregate.Create(D);
  FItems[FreeSlot]:=Result;
end;
function TMonitorScope.Read(ID:Int64):TMonitorSnapshot;
begin Result:=Find(ID).Committed end;
procedure TMonitorScope.Stage(ID:Int64; Target:TMonitorHealth);
begin Find(ID).Stage(Target) end;
procedure TMonitorScope.Evict(ID:Int64);
var I:Integer; D:TMonitorSnapshot;
begin
  Guard;
  for I:=0 to High(FItems) do if FItems[I]<>nil then
  begin
    D:=FItems[I].Committed;
    if D.ID=ID then
    begin
      Require(not FItems[I].Dirty,'Dirty eviction blocked');
      FItems[I].Free; FItems[I]:=nil; Exit;
    end;
  end;
end;
procedure TMonitorScope.Abort;
var I:Integer;
begin
  Guard;
  for I:=0 to High(FItems) do if FItems[I]<>nil then FItems[I].Abort;
end;
function TMonitorScope.DirtyCount:Integer;
var I:Integer;
begin
  Guard; Result:=0;
  for I:=0 to High(FItems) do if FItems[I]<>nil then
    if FItems[I].Dirty then Inc(Result);
end;
function TMonitorScope.SameResident(ID:Int64):Boolean;
var A,B:TMonitorAggregate;
begin A:=Find(ID); B:=Find(ID); Result:=A=B end;
function TMonitorScope.Commit:TCommitOutcome;
var C:TMonitorChanges; I,J:Integer;
begin
  Guard; SetLength(C,DirtyCount);
  if Length(C)=0 then begin Result:=coCommitted; Exit end;
  J:=0;
  for I:=0 to High(FItems) do if FItems[I]<>nil then
    if FItems[I].Dirty then begin C[J]:=FItems[I].Pending; Inc(J) end;
  try
    Result:=FStore.Commit(C);
  except
    // Non assumere rollback: il commit potrebbe essere gia' avvenuto.
    // Vietare ogni riuso dello scope; il chiamante deve riconciliare.
    FPoisoned:=True; Clear; raise;
  end;
  case Result of
    coCommitted:
      for I:=0 to High(FItems) do if FItems[I]<>nil then FItems[I].Publish;
    coConflict: Clear; // anche snapshot non dirty potrebbero essere obsoleti
    coRolledBack: Abort; // rollback noto, ripristino staging
  end;
end;
end.
