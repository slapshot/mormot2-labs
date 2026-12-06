program Lab30cUnicode;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.base, mormot.core.unicode,
  mormot.core.collections, mormot.core.perf, mormot.core.test, lab.native.runner;

procedure Check(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

function FromHex(const H: string): RawUtf8;
var I: Integer;
begin
  Check(Length(H) mod 2 = 0, 'Hex length');
  SetLength(Result, Length(H) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(StrToInt('$' + Copy(H, I*2-1, 2)));
end;

function AsHex(const S: RawUtf8): string;
var I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    Result := Result + IntToHex(Ord(S[I]), 2);
  if Result = '' then Result := '-';
end;

procedure Validation;
const
  Sizes: array[0..8] of Integer = (1,15,16,31,32,63,64,127,128);
  Bad: array[0..5] of string = ('00','80','C080','EDA080','F4908080','F09F98');
var I,J,K,N: Integer; S,T: RawUtf8;
begin
  // Posizioni intorno ai blocchi SIMD; suffisso invalido o sequenza troncata.
  for I := Low(Sizes) to High(Sizes) do
  begin
    N := Sizes[I];
    SetLength(S,N);
    FillChar(S[1],N,Ord('A'));
    for J := -1 to High(Bad) do
    begin
      T := S;
      if J >= 0 then T := T + FromHex(Bad[J]);
      for K := 0 to 1 do
      begin
        if K = 1 then T := T + 'Z';
        WriteLn('VALID ',N,' ',J,' ',K,' ',Ord(IsValidUtf8Small(T)),' ',
          Ord(IsValidUtf8(T)),' ',Ord(IsValidUtf8NotVoid(T)));
      end;
    end;
  end;
  // NotVoid significa no NUL, non necessariamente testo non vuoto.
  T := '';
  WriteLn('EMPTY ', Ord(IsValidUtf8Small(T)), ' ', Ord(IsValidUtf8(T)),
    ' ', Ord(IsValidUtf8NotVoid(T)));
end;

procedure Comparison;
const
  LeftHex: array[0..5] of string =
    ('416C706861','636166C3A9','CEB1','C3A9','53747261C39F65','4162');
  RightHex: array[0..5] of string =
    ('614C504841','43414645','CE91','65CC81','53545241535345','4163');
var I: Integer; A,B: RawUtf8;
begin
  for I := Low(LeftHex) to High(LeftHex) do
  begin
    A := FromHex(LeftHex[I]); B := FromHex(RightHex[I]);
    WriteLn('COMPARE ',I,' ',Ord(A=B),' ',
      Ord(Utf8ILComp(pointer(A),pointer(B),Length(A),Length(B))=0),' ',
      Ord(Utf8ILCompReference(pointer(A),pointer(B),Length(A),Length(B))=0),' ',
      AsHex(UpperCaseReference(A)));
  end;
end;

procedure Truncation;
const
  Hex: array[0..3] of string =
    ('41C3A942','C3A9','F09F988041','65CC815A');
var I,N: Integer; A,B: RawUtf8; Changed: Boolean; L: PtrInt;
begin
  // Solo input valido. Osserviamo anche limiti esatti su sequenze multibyte.
  // Non imporre una semantica "massimo prefisso" che il pin non promette.
  for I := Low(Hex) to High(Hex) do
  begin
    A := FromHex(Hex[I]);
    for N := 0 to Length(A)+1 do
    begin
      B := A;
      Changed := Utf8TruncateToLength(B,N);
      L := Utf8TruncatedLength(A,N);
      WriteLn('TRUNC ',I,' ',N,' ',Ord(Changed),' ',AsHex(B),' ',L);
    end;
  end;
  // Utf8TruncateToUnicodeLength e' rinviata: il sorgente richiede probe separato
  // sui limiti di surrogate e sui casi che potrebbero produrre byte incompleti.
end;

procedure Managed;
var A,B,C: RawUtf8; L: IList<RawUtf8>; I: Integer;
begin
  A := FromHex('636166C3A9');
  B := A;
  UniqueString(B); // rendere esclusivo il buffer prima di scrivere via pointer
  B[1] := 'C';
  Check(A = FromHex('636166C3A9'),'Source changed');
  Check(B = FromHex('436166C3A9'),'Copy mismatch');
  L := Collections.NewList<RawUtf8>;
  L.Add(A);
  L.Add(B);
  A := ''; B := '';
  C := L[0];
  L := nil; // C conserva una referenza forte alla stringa
  Check(C = FromHex('636166C3A9'),'Managed lifetime');
  for I := 1 to 1000 do
  begin
    L := Collections.NewList<RawUtf8>;
    L.Add(C);
    L.Add(C);
    L := nil;
  end;
  WriteLn('MANAGED ',AsHex(C));
end;

function Corpus(const Kind: string; N: Integer; Alternate: Boolean): RawUtf8;
var P: RawUtf8; I: Integer;
begin
  if Kind = 'ascii' then
  begin
    if Alternate then P := 'ABCDEFGHIJKLMNOP'
    else P := 'abcdefghijklmnop';
  end
  else if Kind = 'mixed' then
  begin
    if Alternate then P := FromHex('61C3A9CEB1E4B8ADF09F988065CC817A')
    else P := FromHex('41C3A9CEB1E4B8ADF09F988065CC815A');
  end
  else raise Exception.Create('Corpus');
  Check((Length(P)=16) and (N mod 16=0),'Fixture size');
  SetLength(Result,N);
  for I := 0 to N div 16-1 do
    Move(P[1],Result[I*16+1],16);
end;

procedure Benchmark(const Mode,Kind: string; N: Integer);
var A,B,C: RawUtf8; W: UnicodeString; I,R: Integer;
    T: TPrecisionTimer; Elapsed,Sum: Int64; Good: Boolean;
begin
  A := Corpus(Kind,N,False);
  B := Corpus(Kind,N,True);
  R := 4194304 div N;
  Sum := 0;
  T.Start;
  for I := 1 to R do
  begin
    if Mode='scalar' then Good := IsValidUtf8Small(A)
    else if Mode='dispatch' then Good := IsValidUtf8(A)
    else if Mode='strict' then Good := IsValidUtf8NotVoid(A)
    else if Mode='latin' then
      Good := Utf8ILComp(pointer(A),pointer(B),N,N)=0
    else if Mode='reference' then
      Good := Utf8ILCompReference(pointer(A),pointer(B),N,N)=0
    else if Mode='roundtrip' then
    begin
      W := Utf8DecodeToUnicodeString(A);
      C := UnicodeStringToUtf8(W);
      Good := (C=A);
    end
    else raise Exception.Create('Mode');
    Check(Good,'Benchmark result');
    Inc(Sum,N);
  end;
  Elapsed := T.StopInMicroSec;
  WriteLn('COUNT ',N);
  WriteLn('ITERATIONS ',R);
  WriteLn('CHECKSUM ',Sum);
  WriteLn('ELAPSED_US ',Elapsed);
  WriteLn('UTF16_UNITS ',Length(Utf8DecodeToUnicodeString(A)));
end;

type
  TUnicodeTests = class(TSynTestCase)
  published
    procedure ValidUtf8;
    procedure InvalidUtf8;
    procedure AsciiComparison;
    procedure ManagedLifetime;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Unicode;
  end;

procedure TUnicodeTests.ValidUtf8;
const Valid: array[0..4] of string =
  ('41','C3A9','CEB1','E4B8AD','F09F9880');
var I: Integer; S: RawUtf8;
begin
  for I := Low(Valid) to High(Valid) do begin
    S := FromHex(Valid[I]);
    Self.Check(IsValidUtf8Small(S), 'Scalar validity');
    Self.Check(IsValidUtf8(S), 'Dispatch validity');
    Self.Check(IsValidUtf8NotVoid(S), 'Text validity');
    Self.Check(UnicodeStringToUtf8(Utf8DecodeToUnicodeString(S))=S,
      'Round-trip bytes');
  end;
end;

procedure TUnicodeTests.InvalidUtf8;
const Bad: array[0..4] of string =
  ('80','C080','EDA080','F4908080','F09F98');
var I: Integer; S: RawUtf8;
begin
  for I := Low(Bad) to High(Bad) do begin
    S := FromHex(Bad[I]);
    Self.Check(not IsValidUtf8Small(S), 'Scalar rejects invalid sequence');
    Self.Check(not IsValidUtf8(S), 'Dispatch rejects invalid sequence');
    Self.Check(not IsValidUtf8NotVoid(S), 'Text rejects invalid sequence');
  end;
  S := FromHex('410042');
  Self.Check(not IsValidUtf8NotVoid(S), 'Text rejects embedded NUL');
end;

procedure TUnicodeTests.AsciiComparison;
var A,B: RawUtf8;
begin
  A := 'Alpha'; B := 'aLPHA';
  Self.Check(A<>B, 'Byte strings differ');
  Self.Check(Utf8ILComp(pointer(A),pointer(B),Length(A),Length(B))=0,
    'Case-insensitive ASCII');
  Self.Check(Utf8ILCompReference(pointer(A),pointer(B),Length(A),Length(B))=0,
    'Reference case-insensitive ASCII');
end;

procedure TUnicodeTests.ManagedLifetime;
begin
  Managed;
  Self.Check(True, 'Managed ownership checks completed');
end;

procedure TLabSuite.Unicode;
begin
  AddCase(TUnicodeTests);
end;

var Mode: string; N: Integer;
begin
  if (ParamCount = 1) and (ParamStr(1) = 'test') then
  begin
    RunNativeSuite(TLabSuite, 'Lab 30c - native regression');
    Exit;
  end;
  ExitCode := 2;
  try
    Mode := ParamStr(1);
    if ParamCount=1 then
    begin
      if Mode='validation' then Validation
      else if Mode='comparison' then Comparison
      else if Mode='truncation' then Truncation
      else if Mode='managed' then Managed
      else Halt(2);
    end
    else if (ParamCount=3) and TryStrToInt(ParamStr(3),N) and
      ((N=64) or (N=4096) or (N=65536)) then
      Benchmark(Mode,ParamStr(2),N)
    else Halt(2);
    WriteLn('PASS Lab 30C');
    ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); ExitCode := 1 end;
  end;
end.
