unit lab.hb.policy;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  lab.hb.domain,
  lab.hb.contracts;

type
  // Contratto temporale esplicito:
  // [0,Interval] = Alive, (Interval,Interval+Grace] = Late,
  // (Interval+Grace,inf) = Offline. Nessuna osservazione = Unknown.
  TLabIntervalPolicy = class(TInterfacedObject, ILabPolicyEvaluator)
  private
    FIntervalMs: Int64;
    FGraceMs: Int64;
  public
    constructor Create(AIntervalMs, AGraceMs: Int64);
    function Evaluate(const State: TLabMonitorSnapshot;
      NowMs: Int64): TLabVerdict;
  end;

implementation

constructor TLabIntervalPolicy.Create(AIntervalMs, AGraceMs: Int64);
begin
  inherited Create;
  if (AIntervalMs <= 0) or (AGraceMs < 0) then
    raise Exception.Create('Invalid interval or grace period');
  FIntervalMs := AIntervalMs;
  FGraceMs := AGraceMs;
end;

function TLabIntervalPolicy.Evaluate(const State: TLabMonitorSnapshot;
  NowMs: Int64): TLabVerdict;
var
  Age: Int64;
begin
  Result.Mode := State.Mode;
  Result.Health := fhUnknown;
  Result.Liveness := lvUnknown;
  // Maintenance e pausa non riscrivono mai l'evidenza o la liveness.
  // La decisione sugli incidenti/outbox NON appartiene a questa strategy.
  Result.NotificationsSuppressed := State.Mode <> amEnabled;

  if not State.HasEvidence then
    Exit;

  Result.Health := State.Health;

  // Se l'orologio retrocede, fail closed: non deduciamo una recovery.
  if (NowMs < 0) or (State.LastReceivedAtMs < 0) or
     (NowMs < State.LastReceivedAtMs) then
    Exit;

  Age := NowMs - State.LastReceivedAtMs;
  if Age <= FIntervalMs then
    Result.Liveness := lvAlive
  else if (Age - FIntervalMs) <= FGraceMs then
    Result.Liveness := lvLate
  else
    Result.Liveness := lvOffline;
end;

end.
