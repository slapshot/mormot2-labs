unit lab.hb.domain;

{$mode delphi}{$H+}

interface

uses
  SysUtils;

type
  // Queste dimensioni non vanno mai fuse in un unico stato "healthy".
  TLabLiveness = (lvUnknown, lvAlive, lvLate, lvOffline);
  TLabFunctionalHealth = (fhUnknown, fhHealthy, fhDegraded, fhFailed);
  TLabAdminMode = (amEnabled, amMaintenance, amPaused);

  // adUnauthorized e' restituito dal caso d'uso, non dall'aggregate:
  // le credenziali e gli scope sono una decisione del server.
  TLabAdmission = (adAccepted, adUnauthorized, adInvalid, adWrongAsset,
    adStale, adReplay, adFuture, adClockRollback);

  // Il probe puo' riportare CollectedAtMs ma non il timestamp di ricezione.
  // ProducerKey e AssetKey NON sono una fonte di autorizzazione da soli.
  TLabObservation = record
    AssetKey: string;
    ProducerKey: string;
    EventId: string;
    CollectedAtMs: Int64;
    Health: TLabFunctionalHealth;
  end;

  // Snapshot immutabile per il policy evaluator. Il tempo autorevole
  // e' LastReceivedAtMs, scritto dal caso d'uso tramite IClock.
  TLabMonitorSnapshot = record
    HasEvidence: Boolean;
    LastReceivedAtMs: Int64;
    LastCollectedAtMs: Int64;
    Health: TLabFunctionalHealth;
    Mode: TLabAdminMode;
  end;

  TLabVerdict = record
    Liveness: TLabLiveness;
    Health: TLabFunctionalHealth;
    Mode: TLabAdminMode;
    NotificationsSuppressed: Boolean;
  end;

  // Aggregate volutamente senza ereditarieta' ORM: serve a isolare e
  // testare invarianti candidate, senza vincolare un prodotto.
  TLabHeartbeatMonitor = class
  private
    FAssetKey: string;
    FMaxSampleAgeMs: Int64;
    FHasEvidence: Boolean;
    FLastReceivedAtMs: Int64;
    FLastCollectedAtMs: Int64;
    FLastEventId: string;
    FHealth: TLabFunctionalHealth;
    FMode: TLabAdminMode;
  public
    constructor Create(const AAssetKey: string; AMaxSampleAgeMs: Int64);
    // Chiamare solo DOPO autenticazione e controllo scope lato server.
    // Nel lab la deduplica e' limitata all'ultimo evento e al timestamp
    // crescente; la garanzia globale richiede UNIQUE su storage durevole.
    function Admit(const Evidence: TLabObservation;
      ReceivedAtMs: Int64): TLabAdmission;
    function Snapshot: TLabMonitorSnapshot;
    procedure SetMode(AMode: TLabAdminMode);
    property AssetKey: string read FAssetKey;
  end;

implementation

constructor TLabHeartbeatMonitor.Create(const AAssetKey: string;
  AMaxSampleAgeMs: Int64);
begin
  inherited Create;
  if (AAssetKey = '') or (AMaxSampleAgeMs < 0) then
    raise Exception.Create('Invalid monitor identity or max evidence age');
  FAssetKey := AAssetKey;
  FMaxSampleAgeMs := AMaxSampleAgeMs;
  FHealth := fhUnknown;
  FMode := amEnabled;
end;

function TLabHeartbeatMonitor.Admit(const Evidence: TLabObservation;
  ReceivedAtMs: Int64): TLabAdmission;
begin
  // Validation e' fail-closed: nessun campo muta in un percorso di rifiuto.
  if (Evidence.AssetKey = '') or (Evidence.ProducerKey = '') or
     (Evidence.EventId = '') or (Evidence.CollectedAtMs < 0) or
     (ReceivedAtMs < 0) then
    Exit(adInvalid);

  if Evidence.AssetKey <> FAssetKey then
    Exit(adWrongAsset);

  // Il tempo server non puo' retrocedere dopo un'evidenza acquisita.
  if FHasEvidence and (ReceivedAtMs < FLastReceivedAtMs) then
    Exit(adClockRollback);

  if Evidence.CollectedAtMs > ReceivedAtMs then
    Exit(adFuture);

  // Con ReceivedAtMs >= CollectedAtMs >= 0 la differenza non overflow.
  if ReceivedAtMs - Evidence.CollectedAtMs > FMaxSampleAgeMs then
    Exit(adStale);

  // Protezione locale contro replay e dati fuori ordine. NON sostituisce
  // una UNIQUE(ProducerId,EventId) persistita o l'autenticazione reale.
  if FHasEvidence and
     ((Evidence.EventId = FLastEventId) or
      (Evidence.CollectedAtMs <= FLastCollectedAtMs)) then
    Exit(adReplay);

  FHasEvidence := True;
  FLastReceivedAtMs := ReceivedAtMs;
  FLastCollectedAtMs := Evidence.CollectedAtMs;
  FLastEventId := Evidence.EventId;
  FHealth := Evidence.Health;
  Result := adAccepted;
end;

function TLabHeartbeatMonitor.Snapshot: TLabMonitorSnapshot;
begin
  Result.HasEvidence := FHasEvidence;
  Result.LastReceivedAtMs := FLastReceivedAtMs;
  Result.LastCollectedAtMs := FLastCollectedAtMs;
  Result.Health := FHealth;
  Result.Mode := FMode;
end;

procedure TLabHeartbeatMonitor.SetMode(AMode: TLabAdminMode);
begin
  FMode := AMode;
end;

end.
