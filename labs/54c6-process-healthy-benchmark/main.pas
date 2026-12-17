program NativeProcessHealthyBenchmark;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.perf;

const
  LARGE_BYTES = 8 * 1024 * 1024;

type
  TChannel = (chOut, chErr);
  TObserver = class
  private
    FLarge: Boolean;
    FCount: array[TChannel] of Int64;
    FCalls: array[TChannel] of Int64;
    FInvalid: Boolean;
    function Receive(Channel: TChannel; const Text: RawByteString): Boolean;
  public
    constructor Create(ALarge: Boolean);
    function OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
    function OnError(const Text: RawByteString; Pid: Cardinal): Boolean;
    function Valid: Boolean;
  end;

const
  SmallPayload: array[TChannel] of RawByteString = ('hello', 'world');

var
  ZeroBlock: array[0..65535] of Byte;

constructor TObserver.Create(ALarge: Boolean);
begin
  inherited Create;
  FLarge := ALarge;
end;

function TObserver.Receive(Channel: TChannel; const Text: RawByteString): Boolean;
var
  I, N: Integer;
begin
  Inc(FCalls[Channel]);
  if FLarge then
  begin
    I := 1;
    while I <= Length(Text) do
    begin
      N := Length(Text) - I + 1;
      if N > SizeOf(ZeroBlock) then
        N := SizeOf(ZeroBlock);
      if not CompareMem(@Text[I], @ZeroBlock[0], N) then
        FInvalid := True;
      Inc(I, N);
    end;
  end
  else
    for I := 1 to Length(Text) do
      if FCount[Channel] + I > Length(SmallPayload[Channel]) then
        FInvalid := True
      else if Text[I] <> SmallPayload[Channel][FCount[Channel] + I] then
        FInvalid := True;
  Inc(FCount[Channel], Length(Text));
  Result := True;
end;

function TObserver.OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
begin
  Result := Receive(chOut, Text);
end;

function TObserver.OnError(const Text: RawByteString; Pid: Cardinal): Boolean;
begin
  Result := Receive(chErr, Text);
end;

function TObserver.Valid: Boolean;
var
  Expected: Int64;
begin
  if FLarge then
    Expected := LARGE_BYTES
  else
    Expected := 5;
  Result := not FInvalid and (FCount[chOut] = Expected) and
    (FCount[chErr] = Expected) and (FCalls[chOut] > 0) and
    (FCalls[chErr] > 0);
end;

procedure Measure(ALarge: Boolean; out Micros, Bytes, Calls: Int64);
const
  SmallScript = 'printf hello && printf world >&2';
  LargeScript = 'head -c 8388608 /dev/zero && head -c 8388608 /dev/zero >&2';
var
  P: TExternalProcess;
  O: TObserver;
  Timer: TPrecisionTimer;
  Command: RawByteString;
begin
  if ALarge then
    Command := LargeScript
  else
    Command := SmallScript;
  Timer.Start;
  O := TObserver.Create(ALarge);
  try
    P := TExternalProcess.Create;
    try
      P.OnOutput := O.OnOutput;
      P.OnError := O.OnError;
      if not P.Start(['/bin/sh', '-c', Command], '', '',
        RUN_PROCESS - [roStderrMerge] + [roStderrPipe, roCloseChildren]) then
        raise Exception.Create('Benchmark child start failed');
      if P.WaitFor(15000) <> 0 then
        raise Exception.Create('Benchmark child did not exit successfully');
      if P.ExitCode <> 0 then
        raise Exception.Create('Unexpected child exit code');
      if (P.ReadAvailable <> '') or (P.ReadErrorAvailable <> '') then
        raise Exception.Create('Unexpected retained output');
    finally
      P.Free;
    end;
    // The timer includes child startup, callback validation, wait and join.
    Micros := Timer.StopInMicroSec;
    if not O.Valid then
      raise Exception.Create('Callback payload mismatch');
    Bytes := O.FCount[chOut] + O.FCount[chErr];
    Calls := O.FCalls[chOut] + O.FCalls[chErr];
  finally
    O.Free;
  end;
end;

var
  Workload: string;
  Large: Boolean;
  N, I: Integer;
  Micros, Bytes, Calls: Int64;
begin
  if ParamCount <> 2 then
    raise Exception.Create('Usage: benchmark small|large repetitions');
  Workload := ParamStr(1);
  if (Workload <> 'small') and (Workload <> 'large') then
    raise Exception.Create('Invalid workload');
  if not TryStrToInt(ParamStr(2), N) or (N < 1) or (N > 100) then
    raise Exception.Create('Invalid repetitions');
  Large := Workload = 'large';
  for I := 1 to N do
  begin
    Measure(Large, Micros, Bytes, Calls);
    if Micros <= 0 then
      raise Exception.Create('Invalid measured duration');
    WriteLn('EP01_BENCH ', Workload, ' ', I, ' ', Micros, ' ', Bytes, ' ', Calls);
  end;
end.
