unit lab.ext.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // Sono tre situazioni distinte: osservazione, assenza e fallimento tecnico.
  TLabProbeStatus = (psEvidence, psNoEvidence, psError);
  TLabHealth = (hsUnknown, hsHealthy, hsDegraded, hsLate);

  // DTO interno al lab: non e' una tabella TOrm ne' un messaggio HTTP.
  TLabObservation = record
    MetricKey: RawUtf8;
    Value: Int64;
    CollectedAtUtc: Int64; // Epoch seconds UTC: tempo simulato e deterministico.
  end;

  TLabRunResult = record
    ProbeStatus: TLabProbeStatus;
    Health: TLabHealth;
  end;

  ILabClock = interface
    ['{C0AB2FA0-6579-4AFC-9078-AD7540F249E0}']
    function UtcNowSeconds: Int64;
  end;

  // Pull probe. Nessuna persistenza, nessuna decisione di salute.
  ILabProbe = interface
    ['{586BF271-49BD-4E99-872C-2BAB3E3A33C4}']
    function Collect(out Sample: TLabObservation): TLabProbeStatus;
  end;

  // Strategy pura: l'orologio e' passato come valore, non letto dal sistema.
  ILabPolicy = interface
    ['{67905B4B-A3FC-4C89-A686-C73BAF6D707B}']
    function Evaluate(const Sample: TLabObservation; NowUtc: Int64): TLabHealth;
  end;

implementation

end.
