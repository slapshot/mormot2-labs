unit lab.bom.domain;
{$mode delphi}{$H+}
interface
uses SysUtils;
type
  TMonitorHealth = (mhUnknown, mhAlive, mhOffline);
  // Snapshot per valore: nessun riferimento mutabile esce dallo scope.
  TMonitorSnapshot = record
    ID, Revision: Int64;
    Health: TMonitorHealth;
  end;
  TMonitorChanges = array of TMonitorSnapshot;
  // Aggregato didattico: staging separato dalla versione confermata.
  // Il solo coordinatore dello scope puo' invocare i metodi mutanti.
  TMonitorAggregate = class
  private
    FCommitted: TMonitorSnapshot;
    FTarget: TMonitorHealth;
  public
    constructor Create(const Data: TMonitorSnapshot);
    procedure Stage(Target: TMonitorHealth);
    function Dirty: Boolean;
    function Committed: TMonitorSnapshot;
    function Pending: TMonitorSnapshot;
    procedure Publish;
    procedure Abort;
  end;
procedure Require(Condition: Boolean; const Msg: string);
implementation
procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then raise Exception.Create(Msg);
end;
constructor TMonitorAggregate.Create(const Data: TMonitorSnapshot);
begin
  inherited Create;
  Require((Data.ID>0) and (Data.Revision>=0) and
    (Ord(Data.Health)<=Ord(High(TMonitorHealth))), 'Invalid snapshot');
  FCommitted:=Data; FTarget:=Data.Health;
end;
procedure TMonitorAggregate.Stage(Target: TMonitorHealth);
begin
  Require(Target in [mhAlive,mhOffline], 'Invalid evaluation');
  Require(FCommitted.Revision<High(Int64), 'Revision exhausted');
  FTarget:=Target;
end;
function TMonitorAggregate.Dirty: Boolean;
begin Result:=FTarget<>FCommitted.Health end;
function TMonitorAggregate.Committed: TMonitorSnapshot;
begin Result:=FCommitted end;
function TMonitorAggregate.Pending: TMonitorSnapshot;
begin
  Require(Dirty,'No pending change');
  Result:=FCommitted; Result.Health:=FTarget;
  // Revision e' quella attesa, non quella nuova.
end;
procedure TMonitorAggregate.Publish;
begin
  // Solo dopo il commit confermato. Nessuna allocazione o I/O.
  if Dirty then begin Inc(FCommitted.Revision); FCommitted.Health:=FTarget end;
end;
procedure TMonitorAggregate.Abort;
begin FTarget:=FCommitted.Health end;
end.
