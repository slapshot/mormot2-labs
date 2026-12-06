unit lab.flush.contracts;
{$mode delphi}{$H+}
interface
type
  TWriteRow = record
    SeqNo, Amount: Int64;
    Sensor: Integer;
    AdmittedUs: Int64;
  end;
  TWriteRows = array of TWriteRow;
  TPopResult = (prRow, prTimeout, prCancelled);
  TFlushReason = (frFull, frDeadline, frDrain);
  TQueueStats = record
    Peak, Accepted, Taken: Integer;
    ProducerWaits, ConsumerWaits: Int64;
  end;
function MakeRow(Seq: Integer): TWriteRow;
implementation
function MakeRow(Seq: Integer): TWriteRow;
begin
  Result.AdmittedUs:=0;
  Result.SeqNo:=Seq;
  Result.Sensor:=(Seq-1) mod 128;
  Result.Amount:=(Seq-1) mod 20001-10000;
end;
end.
