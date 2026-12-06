program Lab11HeartbeatDomain;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  lab.hb.domain,
  lab.hb.contracts,
  lab.hb.policy,
  lab.hb.application,
  lab.hb.fake;

type
  // La fixture possiede il monitor con Free e le dipendenze tramite
  // interfacce COM-style. Gli alias ai fake non sono mai freed direttamente.
  TLabRig = class
  private
    FClockRef: ILabClock;
    FProbeRef: ILabProbe;
    FGateRef: ILabSourceGate;
    FPolicyRef: ILabPolicyEvaluator;
  public
    Monitor: TLabHeartbeatMonitor;
    Clock: TLabFakeClock;  // borrowed alias, valido finche' FClockRef vive
    Probe: TLabFakeProbe;  // borrowed alias, valido finche' FProbeRef vive
    UseCase: TLabHeartbeatUseCase;
    constructor Create;
    destructor Destroy; override;
    procedure ReplaceProbe(const Evidence: TLabObservation);
  end;

  TLab11Tests = class(TSynTestCase)
  published
    procedure UnknownOnColdStart;
    procedure ExactIntervalAndGraceBoundaries;
    procedure TimerReevaluationWithoutNewProbe;
    procedure FunctionalFailureDoesNotRewriteLiveness;
    procedure MaintenanceAndPausePreserveObservedState;
    procedure UnauthorizedAndWrongAssetCannotRecover;
    procedure StaleDuplicateAndReplayCannotRecover;
    procedure ClockRollbackAndFutureAreRejected;
    procedure ProbeFaultLeavesAggregateUnchanged;
    procedure ReplaceProbeUsingStableContracts;
    procedure FreshEvidenceRecoversOfflineAsset;
  end;

  TLab11Suite = class(TSynTests)
  published
    procedure HeartbeatDomainAndPolicy;
  end;

function Evidence(const Asset, Producer, Event: string;
  CollectedAtMs: Int64; Health: TLabFunctionalHealth): TLabObservation;
begin
  Result.AssetKey := Asset;
  Result.ProducerKey := Producer;
  Result.EventId := Event;
  Result.CollectedAtMs := CollectedAtMs;
  Result.Health := Health;
end;

constructor TLabRig.Create;
begin
  inherited Create;
  Monitor := TLabHeartbeatMonitor.Create('asset-router', 5000);
  Clock := TLabFakeClock.Create(100000);
  FClockRef := Clock;
  Probe := TLabFakeProbe.Create(
    Evidence('asset-router', 'producer-1', 'evt-1', 99000, fhHealthy));
  FProbeRef := Probe;
  FGateRef := TLabFakeSourceGate.Create('producer-1', 'asset-router');
  FPolicyRef := TLabIntervalPolicy.Create(60000, 15000);
  UseCase := TLabHeartbeatUseCase.Create(
    Monitor, FClockRef, FProbeRef, FGateRef, FPolicyRef);
end;

destructor TLabRig.Destroy;
begin
  // TLabHeartbeatUseCase conserva un puntatore borrowed al Monitor.
  FreeAndNil(UseCase);
  FPolicyRef := nil;
  FGateRef := nil;
  FProbeRef := nil;
  FClockRef := nil;
  Probe := nil;
  Clock := nil;
  FreeAndNil(Monitor);
  inherited Destroy;
end;

procedure TLabRig.ReplaceProbe(const Evidence: TLabObservation);
begin
  // La composition root puo' sostituire l'adapter senza toccare dominio
  // o policy. Distruggere prima il caso d'uso che detiene il vecchio probe.
  FreeAndNil(UseCase);
  FProbeRef := nil;
  Probe := TLabFakeProbe.Create(Evidence);
  FProbeRef := Probe;
  UseCase := TLabHeartbeatUseCase.Create(
    Monitor, FClockRef, FProbeRef, FGateRef, FPolicyRef);
end;

function ReadLiveness(R: TLabRig): TLabLiveness;
var
  Verdict: TLabVerdict;
begin
  Verdict := R.UseCase.EvaluateNow;
  Result := Verdict.Liveness;
end;

function ReadHealth(R: TLabRig): TLabFunctionalHealth;
var
  Verdict: TLabVerdict;
begin
  Verdict := R.UseCase.EvaluateNow;
  Result := Verdict.Health;
end;

function HasEvidence(R: TLabRig): Boolean;
var
  State: TLabMonitorSnapshot;
begin
  State := R.Monitor.Snapshot;
  Result := State.HasEvidence;
end;

function LastReceivedAt(R: TLabRig): Int64;
var
  State: TLabMonitorSnapshot;
begin
  State := R.Monitor.Snapshot;
  Result := State.LastReceivedAtMs;
end;

procedure TLab11Tests.UnknownOnColdStart;
var
  R: TLabRig;
  V: TLabVerdict;
begin
  R := TLabRig.Create;
  try
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvUnknown, 'Cold start must be Unknown');
    Check(V.Health = fhUnknown, 'Cold start functional health unknown');
    Check(R.Probe.CallCount = 0, 'Evaluation cannot poll the probe');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.ExactIntervalAndGraceBoundaries;
var
  R: TLabRig;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    R.Clock.SetNow(160000);
    Check(ReadLiveness(R) = lvAlive,
      'Age exactly 60s is Alive');
    R.Clock.SetNow(160001);
    Check(ReadLiveness(R) = lvLate,
      'Age 60s+1ms is Late');
    R.Clock.SetNow(175000);
    Check(ReadLiveness(R) = lvLate,
      'Age exactly interval+grace is Late');
    R.Clock.SetNow(175001);
    Check(ReadLiveness(R) = lvOffline,
      'Age past grace is Offline');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.TimerReevaluationWithoutNewProbe;
var
  R: TLabRig;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    Check(R.Probe.CallCount = 1);
    R.Clock.SetNow(170000);
    Check(ReadLiveness(R) = lvLate);
    R.Clock.SetNow(190000);
    Check(ReadLiveness(R) = lvOffline);
    Check(R.Probe.CallCount = 1, 'No new evidence required for timeout');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.FunctionalFailureDoesNotRewriteLiveness;
var
  R: TLabRig;
  V: TLabVerdict;
begin
  R := TLabRig.Create;
  try
    R.Probe.SetObservation(Evidence('asset-router', 'producer-1',
      'evt-1', 99000, fhFailed));
    Check(R.UseCase.CollectOnce = adAccepted);
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvAlive, 'Fresh asset evidence is Alive');
    Check(V.Health = fhFailed, 'Functional health can be Failed');
    R.Clock.SetNow(200000);
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvOffline, 'Timeout operates independently');
    Check(V.Health = fhFailed, 'Time does not rewrite functional evidence');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.MaintenanceAndPausePreserveObservedState;
var
  R: TLabRig;
  V: TLabVerdict;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    R.Clock.SetNow(200000);
    R.Monitor.SetMode(amMaintenance);
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvOffline);
    Check(V.Mode = amMaintenance);
    Check(V.NotificationsSuppressed, 'Maintenance suppresses notifications');
    R.Monitor.SetMode(amPaused);
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvOffline);
    Check(V.NotificationsSuppressed, 'Paused suppresses notifications');
    R.Monitor.SetMode(amEnabled);
    V := R.UseCase.EvaluateNow;
    Check(V.Liveness = lvOffline);
    Check(not V.NotificationsSuppressed, 'Enabled does not suppress');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.UnauthorizedAndWrongAssetCannotRecover;
var
  R: TLabRig;
  E: TLabObservation;
begin
  R := TLabRig.Create;
  try
    E := Evidence('asset-router', 'intruder', 'bad-1', 99000, fhHealthy);
    R.Probe.SetObservation(E);
    Check(R.UseCase.CollectOnce = adUnauthorized, 'Guard must reject producer');
    Check(not HasEvidence(R));
    E := Evidence('asset-other', 'producer-1', 'bad-2', 99001, fhHealthy);
    R.Probe.SetObservation(E);
    Check(R.UseCase.CollectOnce = adUnauthorized, 'Guard must reject scope');
    Check(R.Monitor.Admit(E, 100000) = adWrongAsset,
      'Aggregate checks asset identity independently');
    Check(not HasEvidence(R));
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.StaleDuplicateAndReplayCannotRecover;
var
  R: TLabRig;
  E: TLabObservation;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    Check(R.UseCase.CollectOnce = adReplay, 'Same event is a replay');
    E := Evidence('asset-router', 'producer-1', 'evt-1', 100001, fhHealthy);
    R.Probe.SetObservation(E);
    R.Clock.SetNow(100002);
    Check(R.UseCase.CollectOnce = adReplay, 'Same ID cannot be replayed');
    E := Evidence('asset-router', 'producer-1', 'evt-2', 98000, fhHealthy);
    R.Probe.SetObservation(E);
    R.Clock.SetNow(106000);
    Check(R.UseCase.CollectOnce = adStale, 'Too old to refresh liveness');
    Check(LastReceivedAt(R) = 100000,
      'Rejected samples must not advance the server timestamp');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.ClockRollbackAndFutureAreRejected;
var
  R: TLabRig;
  E: TLabObservation;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    R.Clock.SetNow(99999);
    Check(ReadLiveness(R) = lvUnknown,
      'Clock rollback cannot imply recovery');
    E := Evidence('asset-router', 'producer-1', 'evt-2', 99999, fhHealthy);
    R.Probe.SetObservation(E);
    Check(R.UseCase.CollectOnce = adClockRollback);
    R.Clock.SetNow(100010);
    E := Evidence('asset-router', 'producer-1', 'evt-3', 100011, fhHealthy);
    R.Probe.SetObservation(E);
    Check(R.UseCase.CollectOnce = adFuture, 'Future samples must not count');
    Check(LastReceivedAt(R) = 100000);
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.ProbeFaultLeavesAggregateUnchanged;
var
  R: TLabRig;
  Raised: Boolean;
begin
  R := TLabRig.Create;
  try
    R.Probe.FailNext(1);
    Raised := False;
    try
      R.UseCase.CollectOnce;
    except
      on E: Exception do Raised := True;
    end;
    Check(Raised, 'Injected transport error must propagate');
    Check(not HasEvidence(R), 'No partial mutation');
    Check(R.UseCase.CollectOnce = adAccepted, 'Next probe may succeed');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.ReplaceProbeUsingStableContracts;
var
  R: TLabRig;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    R.Clock.SetNow(101000);
    R.ReplaceProbe(Evidence('asset-router', 'producer-1',
      'evt-2', 100999, fhDegraded));
    Check(R.UseCase.CollectOnce = adAccepted, 'New adapter is pluggable');
    Check(ReadHealth(R) = fhDegraded,
      'New probe evidence is observed');
    Check(R.Probe.CallCount = 1, 'Replacement called once');
  finally
    R.Free;
  end;
end;

procedure TLab11Tests.FreshEvidenceRecoversOfflineAsset;
var
  R: TLabRig;
begin
  R := TLabRig.Create;
  try
    Check(R.UseCase.CollectOnce = adAccepted);
    R.Clock.SetNow(190000);
    Check(ReadLiveness(R) = lvOffline);
    R.Probe.SetObservation(Evidence('asset-router', 'producer-1',
      'evt-2', 189999, fhHealthy));
    Check(R.UseCase.CollectOnce = adAccepted);
    Check(ReadLiveness(R) = lvAlive,
      'Recovery requires fresh authorized asset evidence');
  finally
    R.Free;
  end;
end;

procedure TLab11Suite.HeartbeatDomainAndPolicy;
begin
  AddCase(TLab11Tests);
end;

begin
  if ParamCount <> 0 then
  begin
    WriteLn('Usage: 11-heartbeat-domain (no arguments: native TSynTests)');
    Halt(2);
  end;
  // Il runner mORMot2 legge ParamStr(1) come filename, non come 'test'.
  TLab11Suite.RunAsConsole('Heartbeat - Lab 11 domain and policy');
end.
