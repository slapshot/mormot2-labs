program Lab18ParallelCompute;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils,
  mormot.core.base,
  mormot.core.threads,
  mormot.core.test,
  lab.native.runner,
  lab.parallel.kernel;

type
  TParallelTests = class(TSynTestCase)
  published
    procedure ParallelParity;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure ParallelCompute;
  end;

procedure TParallelTests.ParallelParity;
const
  PARTICIPANTS: array[0..4] of Integer = (1, 2, 4, 8, 16);
var
  Reference, Batch: TComputeBatch;
  Pool: TSynParallelProcess;
  I, J: Integer;
begin
  // Vettore di riferimento noto: primo passo xorshift64 con seed 1.
  Check(ComputeItem(0, 1) = QWord(1082269761), 'Known kernel vector');
  Reference := TComputeBatch.Create(37, 500);
  try
    Reference.ComputeRange(0, 36);
    Batch := TComputeBatch.Create(37, 500);
    try
      for I := Low(PARTICIPANTS) to High(PARTICIPANTS) do
      begin
        Pool := TSynParallelProcess.Create(PARTICIPANTS[I] - 1, 'lab18-test');
        try
          // Riutilizzo dello stesso pool, partizioni non divisibili esattamente.
          for J := 1 to 3 do
          begin
            Batch.Reset;
            Pool.ParallelRunAndWait(Batch.ComputeRange, 37);
            Check(Batch.SameResults(Reference), 'Parallel result equals serial');
          end;
        finally
          Pool.Free;
        end;
      end;
    finally
      Batch.Free;
    end;
  finally
    Reference.Free;
  end;
end;

procedure TLabSuite.ParallelCompute;
begin AddCase(TParallelTests) end;

function Usage: Integer;
begin
  WriteLn('Uso: 18-parallel-compute [partecipanti 1..16 job 1..1024 iterazioni 1..2000000 ripetizioni 1..10]');
  Result := 2;
end;

function Run: Integer;
var
  Participants, Jobs, Iterations, Repetitions, I: Integer;
  Batch: TComputeBatch;
  Pool: TSynParallelProcess;
  Started, Elapsed: QWord;
begin
  if ParamCount <> 4 then
    Exit(Usage);
  if not TryStrToInt(ParamStr(1), Participants) or
     not TryStrToInt(ParamStr(2), Jobs) or
     not TryStrToInt(ParamStr(3), Iterations) or
     not TryStrToInt(ParamStr(4), Repetitions) then
    Exit(Usage);
  if (Participants < 1) or (Participants > 16) or
     (Jobs < Participants) or (Jobs > 1024) or
     (Iterations < 1) or (Iterations > 2000000) or
     (Repetitions < 1) or (Repetitions > 10) then
    Exit(Usage);
  Batch := TComputeBatch.Create(Jobs, Iterations);
  try
    // ParallelRunAndWait usa anche il chiamante in assenza di OnMainThreadIdle.
    // N partecipanti = N-1 thread del pool, baseline 1 = nessun worker.
    Pool := TSynParallelProcess.Create(Participants - 1, 'lab18-compute');
    try
      Pool.ParallelRunAndWait(Batch.ComputeRange, Jobs); // warm-up escluso
      for I := 1 to Repetitions do
      begin
        Batch.Reset; // fuori dalla misura, impedisce il riuso di risultati stantii
        Started := SysUtils.GetTickCount64;
        Pool.ParallelRunAndWait(Batch.ComputeRange, Jobs);
        Elapsed := SysUtils.GetTickCount64 - Started;
        WriteLn('RESULT participants=', Participants, ' jobs=', Jobs,
          ' iterations=', Iterations, ' repetition=', I, ' elapsed_ms=', Elapsed,
          ' checksum=', Batch.Checksum);
      end;
    finally
      Pool.Free;
    end;
  finally
    Batch.Free;
  end;
  Result := 0;
end;

begin
  if ParamCount = 0 then
    RunNativeSuite(TLabSuite, 'Lab 18 - parallel compute')
  else ExitCode := Run;
end.
