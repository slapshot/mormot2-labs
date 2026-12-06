unit lab.parallel.kernel;

{$mode delphi}{$H+}

interface

type
  TComputeResults = array of QWord;

  // Carico sintetico CPU-bound, non un algoritmo di pricing.
  // Input immutabili per la durata di una esecuzione. Ogni indice
  // appartiene a un solo worker; nessuna allocazione nel ciclo caldo.
  TComputeBatch = class
  private
    FIterations: Integer;
    FResults: TComputeResults;
  public
    constructor Create(Jobs, Iterations: Integer);
    procedure Reset;
    procedure ComputeRange(IndexStart, IndexStop: Integer);
    function SameResults(const Other: TComputeBatch): Boolean;
    function Checksum: QWord;
  end;

function ComputeItem(Index, Iterations: Integer): QWord;

implementation

function ComputeItem(Index, Iterations: Integer): QWord;
var
  I: Integer;
  X: QWord;
begin
  // Xorshift deterministico: solo interi e operazioni bitwise.
  // Nessun overflow aritmetico intenzionale o stato globale.
  X := QWord(Index) + 1;
  for I := 1 to Iterations do
  begin
    X := X xor (X shl 13);
    X := X xor (X shr 7);
    X := X xor (X shl 17);
  end;
  Result := X;
end;

constructor TComputeBatch.Create(Jobs, Iterations: Integer);
begin
  inherited Create;
  FIterations := Iterations;
  SetLength(FResults, Jobs);
end;

procedure TComputeBatch.Reset;
begin
  // Solo dal chiamante, prima del dispatch o dopo il join.
  if Length(FResults) > 0 then
    FillChar(FResults[0], Length(FResults) * SizeOf(QWord), 0);
end;

procedure TComputeBatch.ComputeRange(IndexStart, IndexStop: Integer);
var
  I: Integer;
begin
  for I := IndexStart to IndexStop do
    FResults[I] := ComputeItem(I, FIterations);
end;

function TComputeBatch.SameResults(const Other: TComputeBatch): Boolean;
var
  I: Integer;
begin
  Result := False;
  if Length(FResults) <> Length(Other.FResults) then
    Exit;
  for I := 0 to High(FResults) do
    if FResults[I] <> Other.FResults[I] then
      Exit;
  Result := True;
end;

function TComputeBatch.Checksum: QWord;
var
  I: Integer;
begin
  // Riduzione sequenziale dopo il join: nessun accumulatore condiviso.
  Result := 0;
  for I := 0 to High(FResults) do
    Result := ((Result shl 1) or (Result shr 63)) xor FResults[I];
end;

end.
