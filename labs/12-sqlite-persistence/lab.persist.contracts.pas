unit lab.persist.contracts;

{$mode delphi}{$H+}

interface

type
  // Dati di un'osservazione GIA' ammessa dal dominio (Lab 11).
  // Non sono TOrm ne' JSON DTO: il contratto resta indipendente da SQL.
  TLabPersistEvidence = record
    ProducerKey: string;
    EventKey: string;
    AssetKey: string;
    MonitorKey: string;
    CollectedAtMs: Int64;
    ReceivedAtMs: Int64;
    HealthCode: Integer;
  end;

  TLabWriteReceipt = record
    ObservationId: Int64;
    WorkId: Int64;
  end;

  // Port mirato alla singola garanzia: Observation ed EvaluationWork
  // devono essere scritti nella STESSA transazione. Niente CRUD generico.
  ILabAtomicEvidenceWriter = interface
    ['{E5A197F8-B7D6-4A0D-B7CD-21D34E761201}']
    function Append(const Value: TLabPersistEvidence;
      out Receipt: TLabWriteReceipt): Boolean;
  end;

implementation

end.
