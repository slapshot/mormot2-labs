program Lab08Performance;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base,
  mormot.core.os,
  mormot.core.text,
  mormot.core.json; // Init registra TJsonWriter per ObjectToJson()

const
  REPEATS = 5;
  WARMUP_ITERATIONS = 10000;

type
  IBenchEvaluator = interface
    ['{0E1D9520-A4E0-455F-90DC-66CAB946E4EF}']
    function Evaluate(Value: Int64): Int64;
  end;

  // Un override vero: la variabile nel benchmark ha tipo base.
  TBenchEvaluatorBase = class
  public
    function Evaluate(Value: Int64): Int64; virtual; abstract;
  end;

  TBenchVirtualEvaluator = class(TBenchEvaluatorBase)
  public
    function Evaluate(Value: Int64): Int64; override;
  end;

  TBenchInterfaceEvaluator = class(TInterfacedObject, IBenchEvaluator)
  public
    function Evaluate(Value: Int64): Int64;
  end;

  TBenchDto = class(TSynPersistent)
  private
    FValue: Int64;
  published
    property Value: Int64 read FValue write FValue;
  end;

  TBenchBox = class
  public
    Value: Int64;
  end;

  TBenchKind = (bkDirect, bkVirtual, bkInterface, bkJson, bkAllocate);
  TBenchTimings = array[0..REPEATS-1] of Int64;

var
  // Sink assegnato dopo OGNI workload: il risultato e' osservabile.
  PublishedSink: Int64;

function ComputeValue(Value: Int64): Int64;
begin
  Result := ((Value * 33) xor 17) and $FFFF;
end;

function TBenchVirtualEvaluator.Evaluate(Value: Int64): Int64;
begin
  Result := ((Value * 33) xor 17) and $FFFF;
end;

function TBenchInterfaceEvaluator.Evaluate(Value: Int64): Int64;
begin
  Result := ((Value * 33) xor 17) and $FFFF;
end;

function NameOf(Kind: TBenchKind): string;
begin
  case Kind of
    bkDirect: Result := 'direct';
    bkVirtual: Result := 'virtual';
    bkInterface: Result := 'interface';
    bkJson: Result := 'json';
    bkAllocate: Result := 'allocate';
  else
    Result := 'unknown';
  end;
end;

function Measure(Kind: TBenchKind; Iterations: Int64;
  out Checksum: Int64): Int64;
var
  I, Started, Stopped: Int64;
  V: TBenchEvaluatorBase;
  E: IBenchEvaluator;
  Dto: TBenchDto;
  Box: TBenchBox;
  Json: RawUtf8;
begin
  V := nil;
  E := nil;
  Dto := nil;
  Checksum := 0;
  // Setup e cleanup non sono inclusi nei tempi del loop, ma protetti:
  // un errore di setup/preflight deve comunque liberare il DTO.
  try
    case Kind of
    bkVirtual: V := TBenchVirtualEvaluator.Create;
    bkInterface: E := TBenchInterfaceEvaluator.Create;
    bkJson:
      begin
        Dto := TBenchDto.Create;
        // Preflight FUORI dal tempo misurato: il kernel JSON deve produrre
        // davvero l'oggetto atteso, non una stringa vuota / valore fittizio.
        Dto.Value := 42;
        Json := ObjectToJson(Dto);
        if (not IsValidJson(Json, True)) or
           (Pos('"Value":42', Json) = 0) then
          raise Exception.Create('JSON writer is not registered or DTO differs');
      end;
    end;
    QueryPerformanceMicroSeconds(Started);
    case Kind of
      bkDirect:
        for I := 1 to Iterations do
          Inc(Checksum, ComputeValue(I and 1023));
      bkVirtual:
        for I := 1 to Iterations do
          Inc(Checksum, V.Evaluate(I and 1023));
      bkInterface:
        for I := 1 to Iterations do
          Inc(Checksum, E.Evaluate(I and 1023));
      bkJson:
        for I := 1 to Iterations do
        begin
          Dto.Value := I and 1023;
          Json := ObjectToJson(Dto);
          Inc(Checksum, Length(Json));
        end;
      bkAllocate:
        for I := 1 to Iterations do
        begin
          Box := TBenchBox.Create;
          try
            Box.Value := I and 1023;
            Inc(Checksum, Box.Value);
          finally
            Box.Free;
          end;
        end;
    end;
    // QueryPerformanceMicroSeconds restituisce un contatore Int64 (us).
    // MicroSecFrom() formatta una durata in TShort16: non e' numerico.
    QueryPerformanceMicroSeconds(Stopped);
    Result := Stopped - Started;
    PublishedSink := PublishedSink xor Checksum;
  finally
    Dto.Free;
    E := nil; // IBenchEvaluator possiede la classe via refcount.
    V.Free;
  end;
end;

procedure RunBenchmark(Kind: TBenchKind; Iterations: Int64);
var
  Timings: TBenchTimings;
  I, J: Integer;
  Temp, Checksum, FirstChecksum, Elapsed: Int64;
  MedianUs: Int64;
  NsPerOp, OpsPerSecond: Double;
begin
  // Warmup separato: e' un esperimento, non una calibrazione della CPU.
  Measure(Kind, WARMUP_ITERATIONS, Checksum);
  FirstChecksum := 0;

  for I := 0 to REPEATS - 1 do
  begin
    Elapsed := Measure(Kind, Iterations, Checksum);
    if Elapsed <= 0 then
      raise Exception.Create('Benchmark duration too short to measure');
    Timings[I] := Elapsed;
    if I = 0 then
      FirstChecksum := Checksum
    else if FirstChecksum <> Checksum then
      raise Exception.Create('Non-deterministic checksum');
  end;
  // Ordina i cinque tempi in microsecondi; la mediana limita il rumore.
  for I := 1 to REPEATS - 1 do
  begin
    Temp := Timings[I];
    J := I - 1;
    while (J >= 0) and (Timings[J] > Temp) do
    begin
      Timings[J+1] := Timings[J];
      Dec(J);
    end;
    Timings[J+1] := Temp;
  end;
  MedianUs := Timings[REPEATS div 2];
  NsPerOp := (MedianUs * 1000.0) / Iterations;
  OpsPerSecond := (Iterations * 1000000.0) / MedianUs;
  WriteLn('RESULT,', NameOf(Kind), ',', Iterations, ',',
    FormatFloat('0.000', NsPerOp), ',',
    FormatFloat('0.00', OpsPerSecond), ',', FirstChecksum);
end;

type
  TPerformanceTests=class(TSynTestCase)
  published
    procedure DispatchParity;
    procedure JsonFixture;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Performance;
  end;
procedure TPerformanceTests.DispatchParity;
var V:TBenchEvaluatorBase; E:IBenchEvaluator; I:Integer;
begin
  V:=TBenchVirtualEvaluator.Create;
  try
    E:=TBenchInterfaceEvaluator.Create;
    for I:=0 to 1023 do begin
      Check(V.Evaluate(I)=ComputeValue(I),'Virtual parity');
      Check(E.Evaluate(I)=ComputeValue(I),'Interface parity');
    end;
    E:=nil;
  finally V.Free end;
end;
procedure TPerformanceTests.JsonFixture;
var D:TBenchDto; J:RawUtf8;
begin
  D:=TBenchDto.Create;
  try
    D.Value:=42; J:=ObjectToJson(D);
    Check(IsValidJson(J,True),'Valid JSON');
    Check(Pos('"Value":42',J)>0,'Value serialized');
  finally D.Free end;
end;
procedure TLabSuite.Performance;
begin AddCase(TPerformanceTests) end;

var
  Iterations: Int64;
  K: TBenchKind;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 08 - performance'); Exit end;
  DefaultFormatSettings.DecimalSeparator := '.';
  if (ParamCount <> 1) or
     (not TryStrToInt64(ParamStr(1), Iterations)) or
     (Iterations < 10000) or (Iterations > 50000000) then
  begin
    WriteLn('Usage: 08-performance <iterations 10000..50000000>');
    Halt(2);
  end;
  WriteLn('BENCHMARK,Lab08,one-thread,5-repetitions,median,iterations=', Iterations);
  WriteLn('RESULT_HEADER,case,iterations,median_ns_per_op,ops_per_second,checksum');
  for K := Low(TBenchKind) to High(TBenchKind) do
    RunBenchmark(K, Iterations);
  WriteLn('END,checksum_sink=', PublishedSink);
end.
