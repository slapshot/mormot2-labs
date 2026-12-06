program Lab10DynamicPolymorphism;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.os,
  mormot.core.test,
  lab.poly.contracts,
  lab.poly.impl,
  lab.poly.workload;

const
  REPEATS = 7;
  MODE_COUNT = 4;
  WARMUP = 10000;

type
  TTimingSamples = array[TLabDispatchKind, 0..REPEATS - 1] of Int64;

  TLab10Tests = class(TSynTestCase)
  published
    procedure RuntimeSelectionUsesBoth;
    procedure AllDispatchModesAgree;
    procedure DifferentSeedsChangeDataset;
    procedure InterfaceLifetimeIsReferenceCounted;
  end;

  TLab10Suite = class(TSynTests)
  published
    procedure DynamicPolymorphism;
  end;

  // In questo test isolato la callback di Destroy resta valida sino al
  // rilascio dell'ultima reference; mai adottare puntatori a stack condivisi.
  TCountedTransform = class(TInterfacedObject, ILabTransform)
  private
    FDestroyed: PInteger;
  public
    constructor Create(Destroyed: PInteger);
    destructor Destroy; override;
    function Apply(Value: Int64): Int64;
  end;

var
  // Risultato osservabile fuori dalle regioni temporizzate.
  PublishedSink: Int64;

constructor TCountedTransform.Create(Destroyed: PInteger);
begin
  inherited Create;
  FDestroyed := Destroyed;
end;

destructor TCountedTransform.Destroy;
begin
  Inc(FDestroyed^);
  inherited Destroy;
end;

function TCountedTransform.Apply(Value: Int64): Int64;
begin
  Result := Value;
end;

procedure TLab10Tests.RuntimeSelectionUsesBoth;
var
  W: TLabWorkload;
begin
  W := TLabWorkload.Create(12345);
  try
    Check(W.SelectionCount(0) > 0, 'Alpha must occur at runtime');
    Check(W.SelectionCount(1) > 0, 'Beta must occur at runtime');
    Check(W.SelectionCount(0) + W.SelectionCount(1) = LAB_DATA_COUNT,
      'Every input must select exactly one implementation');
  finally
    W.Free;
  end;
end;

procedure TLab10Tests.AllDispatchModesAgree;
var
  W: TLabWorkload;
  Mode: TLabDispatchKind;
  Expected: Int64;
begin
  W := TLabWorkload.Create(12345);
  try
    Expected := W.ReferenceChecksum(20000);
    Check(Expected > 0, 'Checksum must be observable');
    for Mode := Low(TLabDispatchKind) to High(TLabDispatchKind) do
      Check(W.Run(Mode, 20000) = Expected,
        'Runtime interface, virtual and direct must agree');
  finally
    W.Free;
  end;
end;

procedure TLab10Tests.DifferentSeedsChangeDataset;
var
  A, B: TLabWorkload;
begin
  A := TLabWorkload.Create(1);
  try
    B := TLabWorkload.Create(2);
    try
      Check(A.ReferenceChecksum(LAB_DATA_COUNT) <>
        B.ReferenceChecksum(LAB_DATA_COUNT), 'Seed must affect observations');
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

procedure TLab10Tests.InterfaceLifetimeIsReferenceCounted;
var
  Destroyed: Integer;
  Ref: ILabTransform;
begin
  Destroyed := 0;
  Ref := TCountedTransform.Create(@Destroyed);
  Check(Ref.Apply(9) = 9, 'Interface call must be valid');
  Check(Destroyed = 0, 'Owner still holds interface');
  Ref := nil;
  Check(Destroyed = 1, 'Final Release must destroy exactly once');
end;

procedure TLab10Suite.DynamicPolymorphism;
begin
  AddCase(TLab10Tests);
end;

function ModeName(Mode: TLabDispatchKind): string;
begin
  case Mode of
    dkDirectBranch: Result := 'direct-branch';
    dkVirtual: Result := 'virtual-runtime';
    dkInterface: Result := 'interface-runtime';
    dkInterfaceRebind: Result := 'interface-rebind';
  else
    Result := 'unknown';
  end;
end;

procedure SortSamples(var Samples: TTimingSamples; Mode: TLabDispatchKind);
var
  I, J: Integer;
  Value: Int64;
begin
  for I := 1 to REPEATS - 1 do
  begin
    Value := Samples[Mode, I];
    J := I - 1;
    while (J >= 0) and (Samples[Mode, J] > Value) do
    begin
      Samples[Mode, J + 1] := Samples[Mode, J];
      Dec(J);
    end;
    Samples[Mode, J + 1] := Value;
  end;
end;

procedure Benchmark(Iterations: Int64; Seed: Cardinal);
var
  W: TLabWorkload;
  Samples: TTimingSamples;
  Mode: TLabDispatchKind;
  R, K: Integer;
  Started, Stopped, Duration, Checksum, Expected: Int64;
  MedianUs: Int64;
begin
  W := TLabWorkload.Create(Seed);
  try
    Expected := W.ReferenceChecksum(Iterations);
    if Expected <= 0 then
      raise Exception.Create('Reference checksum must be positive');

    // Tutti i kernel eseguono lo stesso input, gia' controllato prima.
    for Mode := Low(TLabDispatchKind) to High(TLabDispatchKind) do
      if W.Run(Mode, WARMUP) <> W.ReferenceChecksum(WARMUP) then
        raise Exception.Create('Warmup correctness mismatch in ' + ModeName(Mode));

    WriteLn('BENCHMARK,Lab10,single-thread,7-repetitions,median');
    WriteLn('SEED,', Seed);
    WriteLn('SELECTION,alpha=', W.SelectionCount(0),
      ',beta=', W.SelectionCount(1));
    WriteLn('RESULT_HEADER,case,iterations,median_ns_per_op,ops_per_second,checksum');

    // Ordine ruotato per ridurre il bias di posizionamento dei quattro casi.
    // Ogni regione temporizzata include soltanto Run(), non setup/refcount
    // iniziale, check, logging o calcolo della mediana.
    for R := 0 to REPEATS - 1 do
      for K := 0 to MODE_COUNT - 1 do
      begin
        Mode := TLabDispatchKind((R + K) mod MODE_COUNT);
        QueryPerformanceMicroSeconds(Started);
        Checksum := W.Run(Mode, Iterations);
        QueryPerformanceMicroSeconds(Stopped);
        if Checksum <> Expected then
          raise Exception.Create('Checksum mismatch in ' + ModeName(Mode));
        Duration := Stopped - Started;
        if Duration <= 0 then
          raise Exception.Create('Benchmark below timer resolution');
        Samples[Mode, R] := Duration;
        Inc(PublishedSink, Checksum);
      end;

    for Mode := Low(TLabDispatchKind) to High(TLabDispatchKind) do
    begin
      SortSamples(Samples, Mode);
      MedianUs := Samples[Mode, REPEATS div 2];
      WriteLn('RESULT,', ModeName(Mode), ',', Iterations, ',',
        FormatFloat('0.000', (MedianUs * 1000.0) / Iterations), ',',
        FormatFloat('0.00', (Iterations * 1000000.0) / MedianUs), ',',
        Expected);
    end;
    WriteLn('END,checksum_sink=', PublishedSink);
  finally
    W.Free;
  end;
end;

var
  Iterations, Seed: Int64;
begin
  DefaultFormatSettings.DecimalSeparator := '.';
  // TSynTests.RunAsConsole legge ParamStr(1) come percorso per il log.
  // Lanciare la suite senza argomenti: la stringa 'test' veniva scambiata
  // per un file e produceva soltanto l'help, senza eseguire asserzioni.
  if ParamCount = 0 then
    TLab10Suite.RunAsConsole('Heartbeat - Lab 10 dynamic polymorphism')
  else
  begin
    if (ParamCount <> 3) or (ParamStr(1) <> 'bench') or
       (not TryStrToInt64(ParamStr(2), Iterations)) or
       (Iterations < 10000) or (Iterations > 50000000) or
       (not TryStrToInt64(ParamStr(3), Seed)) or
       (Seed < 1) or (Seed > High(LongInt)) then
    begin
      WriteLn('Usage: 10-dynamic-polymorphism [no args: native tests] | bench <iterations 10000..50000000> <seed 1..2147483647>');
      Halt(2);
    end;
    Benchmark(Iterations, Cardinal(Seed));
  end;
end.
