unit lab.writer.contracts;
{$mode delphi}{$H+}
interface
type
  TWriteRow = record
    SeqNo, Amount: Int64;
    Sensor: Integer;
  end;
  TWriteRows = array of TWriteRow;
  TQueueStats = record
    Peak, Accepted, Taken: Integer;
    ProducerWaits, ConsumerWaits: Int64;
  end;
function MakeRow(Seq: Integer): TWriteRow;
implementation
function MakeRow(Seq: Integer): TWriteRow;
begin
  Result.SeqNo:=Seq;
  Result.Sensor:=(Seq-1) mod 128;
  Result.Amount:=(Seq-1) mod 20001-10000;
end;
end.
