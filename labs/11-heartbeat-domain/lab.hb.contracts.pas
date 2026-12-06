unit lab.hb.contracts;

{$mode delphi}{$H+}

interface

uses
  lab.hb.domain;

type
  // Clock esterno al dominio: test e produzione possono usare implementazioni
  // diverse, ma l'istante server non deriva dal JSON del producer.
  ILabClock = interface
    ['{6075A330-58EF-4B12-980D-E36B29D21901}']
    function UtcNowMs: Int64;
  end;

  // Un probe acquisisce una osservazione candidata. Non puo' persisterla,
  // aprire incidenti, decidere permessi o aggiornare direttamente lo stato.
  ILabProbe = interface
    ['{6075A330-58EF-4B12-980D-E36B29D21902}']
    function Collect: TLabObservation;
  end;

  // L'implementazione reale deve risolvere l'identita' del producer dalle
  // credenziali validate dal server, non da un boolean nel payload client.
  ILabSourceGate = interface
    ['{6075A330-58EF-4B12-980D-E36B29D21903}']
    function Allows(const ProducerKey, AssetKey: string): Boolean;
  end;

  // Strategy pura: nessun accesso a rete, DB, clock globale o scheduler.
  ILabPolicyEvaluator = interface
    ['{6075A330-58EF-4B12-980D-E36B29D21904}']
    function Evaluate(const State: TLabMonitorSnapshot;
      NowMs: Int64): TLabVerdict;
  end;

implementation

end.
