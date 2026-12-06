unit lab.jobs.kernel;

{$mode delphi}{$H+}

interface

type
  TJobValues = array of QWord;

function ComputeJob(Index, Jobs, Iterations: Integer; Skew: Boolean): QWord;
function JobChecksum(const Values: TJobValues): QWord;

type
  // Baseline statica: ogni intervallo scrive soltanto i propri indici.
  TStaticBatch = class
  private
    FJobs, FIterations: Integer;
    FSkew: Boolean;
    FValues: TJobValues;
  public
    constructor Create(Jobs, Iterations: Integer; Skew: Boolean);
    procedure ComputeRange(First, Last: Integer);
    function Checksum: QWord;
  end;

implementation

function ComputeJob(Index, Jobs, Iterations: Integer; Skew: Boolean): QWord;
var
  I: Integer;
  X: QWord;
begin
  // Il primo quarto dei job costa 8 volte gli altri: stress delle
  // partizioni statiche. Kernel sintetico, non un algoritmo di pricing.
  if Skew and (Index < Jobs div 4) then
    Iterations := Iterations * 8;
  X := QWord(Index) + 1;
  for I := 1 to Iterations do
  begin
    X := X xor (X shl 13);
    X := X xor (X shr 7);
    X := X xor (X shl 17);
  end;
  Result := X;
end;

function JobChecksum(const Values: TJobValues): QWord;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Values) do
    Result := ((Result shl 1) or (Result shr 63)) xor Values[I];
end;

constructor TStaticBatch.Create(Jobs, Iterations: Integer; Skew: Boolean);
begin
  inherited Create;
  FJobs := Jobs;
  FIterations := Iterations;
  FSkew := Skew;
  SetLength(FValues, Jobs);
end;

procedure TStaticBatch.ComputeRange(First, Last: Integer);
var
  I: Integer;
begin
  for I := First to Last do
    FValues[I] := ComputeJob(I, FJobs, FIterations, FSkew);
end;

function TStaticBatch.Checksum: QWord;
begin
  Result := JobChecksum(FValues);
end;

end.
