unit lab.persist.application;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  lab.persist.contracts;

type
  // L'application orchestra un port; non importa ORM, DB o SQLite.
  TLabPersistIngest = class
  private
    FWriter: ILabAtomicEvidenceWriter;
  public
    constructor Create(const Writer: ILabAtomicEvidenceWriter);
    function RecordAccepted(const Value: TLabPersistEvidence;
      out Receipt: TLabWriteReceipt): Boolean;
  end;

implementation

constructor TLabPersistIngest.Create(const Writer: ILabAtomicEvidenceWriter);
begin
  inherited Create;
  if Writer = nil then
    raise Exception.Create('Missing evidence writer');
  FWriter := Writer;
end;

function TLabPersistIngest.RecordAccepted(const Value: TLabPersistEvidence;
  out Receipt: TLabWriteReceipt): Boolean;
begin
  Receipt.ObservationId := 0;
  Receipt.WorkId := 0;

  // Sono invarianti applicative prima di entrare nella transazione.
  // Auth, replay globale e freschezza completa sono responsabilita'
  // di altri boundary; qui impediamo dati palesemente incoerenti.
  if (Value.ProducerKey = '') or (Value.EventKey = '') or
     (Value.AssetKey = '') or (Value.MonitorKey = '') or
     (Value.CollectedAtMs < 0) or
     (Value.ReceivedAtMs < Value.CollectedAtMs) or
     (Value.ReceivedAtMs > High(Int64) - 60000) then
    Exit(False);

  Result := FWriter.Append(Value, Receipt);
end;

end.
