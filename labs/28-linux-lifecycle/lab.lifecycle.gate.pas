unit lab.lifecycle.gate;
{$mode delphi}{$H+}
interface
type
  TDrainSnapshot=record
    Draining:Boolean;
    Accepted,Finished,Responses,Rejected:Integer;
  end;
  // Stato applicativo indipendente da HTTP, posseduto dal composition root.
  // Il lock linearizza ammissione e inizio drain: nessun nuovo lavoro dopo.
  TDrainGate=class
  private
    FLock:TRTLCriticalSection;
    FState:TDrainSnapshot;
  public
    constructor Create;
    destructor Destroy;override;
    function TryEnter:Boolean;
    procedure Finish;
    procedure ResponseCompleted;
    procedure BeginDrain;
    function Snapshot:TDrainSnapshot;
  end;
implementation
constructor TDrainGate.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;
destructor TDrainGate.Destroy;
begin
  // Il proprietario deve avere gia' terminato tutti i worker HTTP.
  DoneCriticalSection(FLock);
  inherited Destroy;
end;
function TDrainGate.TryEnter:Boolean;
begin
  EnterCriticalSection(FLock);
  try
    // Cap a due lavori: lascia spazio per probe nel pool didattico.
    Result:=not FState.Draining and
      (FState.Accepted-FState.Responses<2) and
      (FState.Accepted<High(Integer));
    if Result then Inc(FState.Accepted)
    else if FState.Rejected<High(Integer) then Inc(FState.Rejected);
  finally LeaveCriticalSection(FLock) end;
end;
procedure TDrainGate.Finish;
begin
  EnterCriticalSection(FLock);
  try Inc(FState.Finished)
  finally LeaveCriticalSection(FLock) end;
end;
procedure TDrainGate.ResponseCompleted;
begin
  EnterCriticalSection(FLock);
  try Inc(FState.Responses)
  finally LeaveCriticalSection(FLock) end;
end;
procedure TDrainGate.BeginDrain;
begin
  EnterCriticalSection(FLock);
  try FState.Draining:=True
  finally LeaveCriticalSection(FLock) end;
end;
function TDrainGate.Snapshot:TDrainSnapshot;
begin
  EnterCriticalSection(FLock);
  try Result:=FState
  finally LeaveCriticalSection(FLock) end;
end;
end.
