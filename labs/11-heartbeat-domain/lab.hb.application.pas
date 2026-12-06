unit lab.hb.application;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  lab.hb.domain,
  lab.hb.contracts;

type
  // Facciata applicativa di esempio: FMonitor e' BORROWED e deve restare
  // vivo sino alla distruzione del caso d'uso; tutte le interfacce sono
  // owned via reference-count, senza Free sulle implementazioni concrete.
  TLabHeartbeatUseCase = class
  private
    FMonitor: TLabHeartbeatMonitor;
    FClock: ILabClock;
    FProbe: ILabProbe;
    FGate: ILabSourceGate;
    FPolicy: ILabPolicyEvaluator;
  public
    constructor Create(AMonitor: TLabHeartbeatMonitor;
      const AClock: ILabClock; const AProbe: ILabProbe;
      const AGate: ILabSourceGate; const APolicy: ILabPolicyEvaluator);
    // Se il probe fallisce, l'eccezione risale e lo stato non muta.
    // Nelle applicazioni reali una raccolta remota e un ingest push
    // sono due adapter; la prova unifica solo la sorgente di evidenza.
    function CollectOnce: TLabAdmission;
    // Nessun probe e nessuna osservazione nuovi: permette rivalutazione
    // esclusivamente in base al tempo, con clock iniettato.
    function EvaluateNow: TLabVerdict;
  end;

implementation

constructor TLabHeartbeatUseCase.Create(AMonitor: TLabHeartbeatMonitor;
  const AClock: ILabClock; const AProbe: ILabProbe;
  const AGate: ILabSourceGate; const APolicy: ILabPolicyEvaluator);
begin
  inherited Create;
  if (AMonitor = nil) or (AClock = nil) or (AProbe = nil) or
     (AGate = nil) or (APolicy = nil) then
    raise Exception.Create('Missing heartbeat dependency');
  FMonitor := AMonitor;
  FClock := AClock;
  FProbe := AProbe;
  FGate := AGate;
  FPolicy := APolicy;
end;

function TLabHeartbeatUseCase.CollectOnce: TLabAdmission;
var
  Candidate: TLabObservation;
begin
  Candidate := FProbe.Collect;
  if not FGate.Allows(Candidate.ProducerKey, Candidate.AssetKey) then
    Exit(adUnauthorized);
  Result := FMonitor.Admit(Candidate, FClock.UtcNowMs);
end;

function TLabHeartbeatUseCase.EvaluateNow: TLabVerdict;
begin
  Result := FPolicy.Evaluate(FMonitor.Snapshot, FClock.UtcNowMs);
end;

end.
