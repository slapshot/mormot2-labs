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
  public
    constructor Create;
    destructor Destroy; override;
    function Read(out Snapshot: TLabDashboardView): Boolean;
    function SetFunctionalHealth(const PublicId, NewHealth: RawUtf8): Boolean;
  end;

implementation

constructor TLabControlRoomService.Create;
begin
  inherited Create;
  InitCriticalSection(FGuard);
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
begin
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
    end;
    Result := True;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

end.
