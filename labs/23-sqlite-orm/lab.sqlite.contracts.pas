unit lab.sqlite.contracts;

{$mode delphi}{$H+}{$codepage utf8}

interface

type
  // Fixture di dominio indipendente dal mapping ORM e dal driver.
  TLabRow = record
    SeqNo: Int64;
    Sensor: Integer;
    Amount: Int64;
    LabelText: UTF8String;
  end;
  TLabRows = array of TLabRow;
  TWriteMode = (wmOrmAuto, wmOrm, wmBatch, wmRawPrepare, wmRawReuse, wmRawMulti);
  TDurability = (duFull, duNormal, duOff);
  TWriteMetrics = record
    Rows, Chunks: Integer;
    ElapsedUs, CommitUs, CommitMaxUs: Int64;
  end;

function MakeRows(Count: Integer): TLabRows;
function ParseMode(const S: string; out Mode: TWriteMode): Boolean;
function ParseDurability(const S: string; out Durability: TDurability): Boolean;

implementation

function MakeRows(Count: Integer): TLabRows;
const
  Labels: array[0..3] of UTF8String = ('camera', 'caffè', 'l''ospite', '');
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
  begin
    Result[I].SeqNo := I + 1;
    Result[I].Sensor := I mod 128;
    Result[I].Amount := I mod 20001 - 10000;
    Result[I].LabelText := Labels[I mod 4];
  end;
end;

function ParseMode(const S: string; out Mode: TWriteMode): Boolean;
begin
  Result := True;
  if S = 'orm-auto' then Mode := wmOrmAuto
  else if S = 'orm' then Mode := wmOrm
  else if S = 'batch' then Mode := wmBatch
  else if S = 'raw-prepare' then Mode := wmRawPrepare
  else if S = 'raw-reuse' then Mode := wmRawReuse
  else if S = 'raw-multi' then Mode := wmRawMulti
  else Result := False;
end;

function ParseDurability(const S: string; out Durability: TDurability): Boolean;
begin
  Result := True;
  if S = 'full' then Durability := duFull
  else if S = 'normal' then Durability := duNormal
  else if S = 'off' then Durability := duOff
  else Result := False;
end;

end.
