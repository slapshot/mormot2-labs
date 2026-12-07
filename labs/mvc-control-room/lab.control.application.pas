unit lab.control.application;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.control.contracts,
  lab.control.domain;

type
  // Un fake thread-safe IN MEMORY con invarianti minime.
  // Non viene spacciato per DB, incident management o liveness reale.
  TLabControlRoomService = class(TInterfacedObject, ILabControlRoom)
  private
    FGuard: TRTLCriticalSection;
    FRouter: TLabAssetState;
    FApi: TLabAssetState;
    FRevision: Integer;
    FEvents: IControlRoomEvents;
  public
    constructor Create(const Events: IControlRoomEvents = nil);
    destructor Destroy; override;
    function Read(out Snapshot: TLabDashboardView): Boolean;
    function SetFunctionalHealth(const PublicId, NewHealth: RawUtf8): Boolean;
  end;

implementation

constructor TLabControlRoomService.Create(const Events: IControlRoomEvents);
begin
  inherited Create;
  InitCriticalSection(FGuard);
  FEvents := Events;
  FRouter.PublicId := 'demo-router';
  FRouter.DisplayName := 'Router demo';
  FRouter.Liveness := 'Alive';
  FRouter.FunctionalHealth := 'Healthy';
  FApi.PublicId := 'demo-api';
  FApi.DisplayName := 'API demo';
  FApi.Liveness := 'Alive';
  FApi.FunctionalHealth := 'Healthy';
  FRevision := 1;
end;

destructor TLabControlRoomService.Destroy;
begin
  FEvents := nil;
  DoneCriticalSection(FGuard);
  inherited Destroy;
end;

function TLabControlRoomService.Read(out Snapshot: TLabDashboardView): Boolean;
begin
  EnterCriticalSection(FGuard);
  try
    Snapshot.Router.PublicId := FRouter.PublicId;
    Snapshot.Router.DisplayName := FRouter.DisplayName;
    Snapshot.Router.Liveness := FRouter.Liveness;
    Snapshot.Router.FunctionalHealth := FRouter.FunctionalHealth;
    Snapshot.Api.PublicId := FApi.PublicId;
    Snapshot.Api.DisplayName := FApi.DisplayName;
    Snapshot.Api.Liveness := FApi.Liveness;
    Snapshot.Api.FunctionalHealth := FApi.FunctionalHealth;
    Snapshot.Revision := FRevision;
  finally
    LeaveCriticalSection(FGuard);
  end;
  Result := True;
end;

function TLabControlRoomService.SetFunctionalHealth(
  const PublicId, NewHealth: RawUtf8): Boolean;
var
  Target: ^TLabAssetState;
  Event: TControlRoomChanged;
begin
  Event.Revision := 0;
  Result := False;
  if not IsValidFunctionalHealth(NewHealth) then
    Exit;
  EnterCriticalSection(FGuard);
  try
    Target := nil;
    if PublicId = FRouter.PublicId then
      Target := @FRouter
    else if PublicId = FApi.PublicId then
      Target := @FApi;
    if Target = nil then
      Exit;
    // Idempotente: ripetere una action non incrementa la revision.
    if Target^.FunctionalHealth <> NewHealth then
    begin
      Target^.FunctionalHealth := NewHealth;
      Inc(FRevision);
      Event.Revision := FRevision;
    end;
    Result := True;
  finally
    LeaveCriticalSection(FGuard);
  end;
  // Invalidation after the successful in-memory state change, outside the
  // core lock. Concurrent notifications may arrive out of revision order.
  // A subscriber failure must not turn a committed command into a rejection.
  if (Event.Revision <> 0) and (FEvents <> nil) then
    try
      FEvents.Changed(Event);
    except
      // Volatile notification only. Transport adapter logs its failures.
    end;
end;

end.
