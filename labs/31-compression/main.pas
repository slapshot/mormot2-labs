program Lab31Compression;
{$mode delphi}{$H+}
uses
  cthreads, Classes, SysUtils,
  mormot.core.base, mormot.core.os, mormot.core.datetime, mormot.core.perf,
  mormot.core.buffers, mormot.core.zip, mormot.lib.lizard,
  mormot.core.test, lab.native.runner;

const MaxPlain = 16 * 1024 * 1024;
      MaxEncoded = 2 * MaxPlain + 65536;

procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

function LoadFixture: RawByteString;
var F: TFileStream;
begin
  F := TFileStream.Create('input.bin', fmOpenRead or fmShareDenyWrite);
  try
    Require((F.Size >= 0) and (F.Size <= MaxPlain), 'Input budget');
    SetLength(Result, F.Size);
    if Length(Result) > 0 then F.ReadBuffer(Result[1], Length(Result));
  finally F.Free end;
end;

procedure SaveFixture(const Name: string; const Data: RawByteString);
var F: TFileStream;
begin
  F := TFileStream.Create(Name, fmCreate);
  try
    if Length(Data) > 0 then F.WriteBuffer(Data[1], Length(Data));
  finally F.Free end;
end;

function SameBytes(const A, B: RawByteString): Boolean;
begin
  Result := Length(A) = Length(B);
  if Result and (Length(A) <> 0) then
    Result := CompareMem(Pointer(A), Pointer(B), Length(A));
end;

procedure Memory(const Prefix: string);
var L: TStringList; S: string; I: Integer;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile('/proc/self/status');
    L.NameValueSeparator := ':';
    S := Trim(L.Values['VmRSS']);
    I := Pos(' ', S);
    Require(I > 0, 'Missing VmRSS');
    WriteLn(Prefix, '_RSS_KIB ', StrToInt(Copy(S, 1, I - 1)));
    S := Trim(L.Values['VmHWM']);
    I := Pos(' ', S);
    Require(I > 0, 'Missing VmHWM');
    WriteLn(Prefix, '_HWM_KIB ', StrToInt(Copy(S, 1, I - 1)));
  finally L.Free end;
end;

function Codec(const Mode: string): TAlgoCompress;
begin
  // I singleton Algo* sono posseduti dal registro globale del framework.
  // Non istanziarli né liberarli a mano.
  if Mode = 'synlz' then Result := AlgoSynLZ
  else if Mode = 'lizard' then Result := AlgoLizard
  else if Mode = 'lizard-fast' then Result := AlgoLizardFast
  else if Mode = 'lizard-huffman' then Result := AlgoLizardHuffman
  else if Mode = 'deflate-frame' then Result := AlgoDeflate
  else Result := nil;
end;

function DecodeFrame(A: TAlgoCompress; const Enc: RawByteString;
  Expected, Limit: Integer; out Dec: RawByteString): Boolean;
var N: Integer;
begin
  // Contratto per fixture locali: l'expected size proviene dal chiamante,
  // non dal frame. Header CRC non è autenticazione e non rende safe un
  // decoder low-level con input ostile e CRC ricostruito.
  Dec := '';
  Result := False;
  if (Expected < 0) or (Expected > Limit) or (Limit > MaxPlain) or
     (Length(Enc) > MaxEncoded) then Exit;
  if Expected = 0 then
  begin
    Result := Enc = ''; // sentinel dell'API mORMot, non un frame gzip
    Exit;
  end;
  N := A.DecompressHeader(Pointer(Enc), Length(Enc));
  if (N <> Expected) or (N <= 0) or (N > Limit) then Exit;
  SetLength(Dec, N);
  Result := A.DecompressBody(Pointer(Enc), Pointer(Dec), Length(Enc), N);
  if not Result then Dec := '';
end;

function DecodeGzip(const Enc: RawByteString; Expected, Limit: Integer;
  out Dec: RawByteString): Boolean;
begin
  Dec := '';
  Result := False;
  if (Expected < 0) or (Expected > Limit) or (Limit > MaxPlain) or
     (Length(Enc) > MaxEncoded) then Exit;
  if Expected = 0 then
  begin
    Result := Enc = ''; // GZWrite al pin restituisce '' per input vuoto
    Exit;
  end;
  if (Limit <= 0) or (Length(Enc) < 18) then Exit;
  // MaxSize=0 significherebbe illimitato; vietato qui.
  Dec := Enc;
  try
    CompressGZip(Dec, False, Limit);
    Result := Length(Dec) = Expected;
  except on E: Exception do
    Result := False;
  end;
  if not Result then Dec := '';
end;

function Decode(A: TAlgoCompress; const Enc: RawByteString;
  Expected, Limit: Integer; out Dec: RawByteString): Boolean;
begin
  if A = nil then Result := DecodeGzip(Enc, Expected, Limit, Dec)
  else Result := DecodeFrame(A, Enc, Expected, Limit, Dec);
end;

procedure Run(const Mode: string);
var A: TAlgoCompress; Plain, Enc, Dec, Bad: RawByteString;
    N, Stored, AlgorithmId, NegativeCount: Integer;
    Timer: TPrecisionTimer; EncodeUs, DecodeUs: QWord;
begin
  A := Codec(Mode);
  Require((Mode = 'gzip') or (A <> nil), 'Codec unavailable or unknown');
  Plain := LoadFixture;
  N := Length(Plain);
  Memory('BEFORE');
  Timer.Start;
  if A = nil then
  begin
    Enc := Plain;
    CompressGZip(Enc, True);
  end
  else
    // trigger 0: tenta compressione per ogni input non vuoto, ma il
    // framework può scegliere stored se il risultato cresce.
    Enc := A.Compress(Plain, 0);
  EncodeUs := Timer.StopInMicroSec;
  Require(Length(Enc) <= MaxEncoded, 'Encoded budget');
  Timer.Start;
  Require(Decode(A, Enc, N, MaxPlain, Dec), 'Decode failed');
  DecodeUs := Timer.StopInMicroSec;
  Require(SameBytes(Plain, Dec), 'Round trip mismatch');
  Stored := 0;
  AlgorithmId := -1;
  if N = 0 then Require(Enc = '', 'Expected empty sentinel')
  else if A <> nil then
  begin
    Require(Length(Enc) > 9, 'Missing frame header');
    AlgorithmId := Ord(Enc[5]); // offset 4, mORMot format
    Stored := Ord(AlgorithmId = 0);
    Require((AlgorithmId = 0) or (AlgorithmId = A.AlgoID), 'Unexpected frame id');
  end
  else Require(Length(Enc) >= 18, 'Missing gzip frame');

  // Misure prima dei negativi e dell'I/O di evidenza.
  Memory('AFTER');
  SaveFixture('encoded.bin', Enc);
  SaveFixture('decoded.bin', Dec);
  NegativeCount := 0;
  if N > 0 then
  begin
    Require(not Decode(A, Enc, N, N - 1, Bad), 'Budget not enforced');
    Inc(NegativeCount);
    Require(not Decode(A, Copy(Enc, 1, 4), N, MaxPlain, Bad), 'Short frame accepted');
    Inc(NegativeCount);
    if A <> nil then
    begin
      // Cambia un byte del payload conservando il CRC originale.
      Bad := Copy(Enc, 1, Length(Enc));
      UniqueString(Bad);
      Bad[Length(Bad)] := AnsiChar(Ord(Bad[Length(Bad)]) xor 1);
      Require(not Decode(A, Bad, N, MaxPlain, Dec), 'CRC-corrupt frame accepted');
      Inc(NegativeCount);
    end;
  end;
  WriteLn('ORIGINAL_BYTES ', N);
  WriteLn('ENCODED_BYTES ', Length(Enc));
  WriteLn('ALGORITHM_ID ', AlgorithmId);
  WriteLn('STORED ', Stored);
  WriteLn('ENCODE_US ', EncodeUs);
  WriteLn('DECODE_US ', DecodeUs);
  WriteLn('NEGATIVE_COUNT ', NegativeCount);
  WriteLn('PASS Lab 31');
end;

type
  TCompressionTests = class(TSynTestCase)
  published
    procedure RoundTripAndBounds;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Compression;
  end;

procedure TCompressionTests.RoundTripAndBounds;
const Modes: array[0..5] of string =
  ('synlz','lizard','lizard-fast','lizard-huffman','deflate-frame','gzip');
var I,J: Integer; A: TAlgoCompress; Plain, Enc, Dec, Bad: RawByteString;
begin
  SetLength(Plain,4096);
  for J := 1 to Length(Plain) do Plain[J] := AnsiChar(J mod 251);
  for I := Low(Modes) to High(Modes) do begin
    A := Codec(Modes[I]);
    Self.Check((Modes[I]='gzip') or (A<>nil), 'Codec available');
    if (Modes[I]<>'gzip') and (A=nil) then Continue;
    if A=nil then begin Enc := Copy(Plain,1,Length(Plain)); CompressGZip(Enc,True) end
    else Enc := A.Compress(Plain,0);
    Self.Check(Decode(A,Enc,Length(Plain),MaxPlain,Dec), 'Decode');
    Self.Check(SameBytes(Plain,Dec), 'Byte equality');
    Self.Check(not Decode(A,Enc,Length(Plain),Length(Plain)-1,Dec), 'Budget');
    Self.Check(not Decode(A,Copy(Enc,1,4),Length(Plain),MaxPlain,Dec), 'Truncated frame');
    if (A<>nil) and (Length(Enc)>9) then begin
      Bad := Copy(Enc,1,Length(Enc));
      UniqueString(Bad);
      Bad[Length(Bad)] := AnsiChar(Ord(Bad[Length(Bad)]) xor 1);
      Self.Check(not Decode(A,Bad,Length(Plain),MaxPlain,Dec), 'CRC corruption');
    end;
    Self.Check(Decode(A,'',0,MaxPlain,Dec) and (Dec=''), 'Empty sentinel');
  end;
end;

procedure TLabSuite.Compression;
begin
  AddCase(TCompressionTests);
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = 'test') then
  begin
    RunNativeSuite(TLabSuite, 'Lab 31 - native regression');
    Exit;
  end;
  ExitCode := 2;
  if ParamCount = 1 then
  try
    Run(ParamStr(1));
    ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL Lab 31: ', E.Message); ExitCode := 1 end;
  end;
end.
