program Lab32Crypto;
{$mode delphi}{$H+}
uses
  cthreads, Classes, SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base, mormot.core.os, mormot.core.datetime, mormot.core.perf,
  mormot.core.text, mormot.crypt.core, mormot.crypt.jwt;

const
  // Chiave pubblica di fixture. NON usare in produzione.
  JwtKey: RawUtf8 = 'lab32-public-fixture-key-0123456789abcdef';
  ExpectedIssuer: RawUtf8 = 'lab-issuer';
  ExpectedSubject: RawUtf8 = 'lab-subject';

procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

function FromHex(const S: string): RawByteString;
var I: Integer;
begin
  Require(Length(S) mod 2 = 0, 'Hex length');
  SetLength(Result, Length(S) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(StrToInt('$' + Copy(S, 2*I-1, 2)));
end;

function SameBytes(const A, B: RawByteString): Boolean;
begin
  Result := Length(A) = Length(B);
  if Result and (Length(A) <> 0) then
    Result := CompareMem(Pointer(A), Pointer(B), Length(A));
end;

function HexOf(const Data; Len: Integer): string;
var P: PByte; I: Integer;
begin
  Result := '';
  P := @Data;
  for I := 1 to Len do
  begin
    Result := Result + LowerCase(IntToHex(P^, 2));
    Inc(P);
  end;
end;

function Payload(N: Integer): RawByteString;
var I: Integer;
begin
  SetLength(Result, N);
  for I := 1 to N do Result[I] := AnsiChar((I-1) mod 251);
end;

procedure Hashes(const Mode: string; N, Reps: Integer);
var Data, Key: RawByteString; H: TSha256Digest; S: RawUtf8;
    I: Integer; T: TPrecisionTimer; Elapsed: QWord;
begin
  Data := Payload(N);
  Key := 'lab32-hmac-public-fixture';
  T.Start;
  for I := 1 to Reps do
    if Mode = 'sha256' then S := Sha256(Data)
    else if Mode = 'sha512' then S := Sha512(Data)
    else HmacSha256(Key, Data, H);
  Elapsed := T.StopInMicroSec;
  if Mode = 'hmac' then S := Sha256DigestToString(H);
  WriteLn('DIGEST ', LowerCase(string(S)));
  WriteLn('BYTES ', N);
  WriteLn('ITERATIONS ', Reps);
  WriteLn('ELAPSED_US ', Elapsed);
end;

procedure HmacKat;
var Key: RawByteString; H: TSha256Digest;
begin
  SetLength(Key, 20);
  FillChar(Key[1], 20, $0b);
  HmacSha256(Key, 'Hi There', H);
  WriteLn('HMAC_KAT ', LowerCase(string(Sha256DigestToString(H))));
end;

// API GCM standard, senza PKCS#7 o layout proprietario: IV 96-bit nei
// primi 12 byte di TAesBlock, AAD prima del payload, tag 128-bit.
// Contesto per singolo messaggio; ownership deterministica.
procedure GcmEncrypt(const Key, Nonce, Aad, Plain: RawByteString;
  out Cipher: RawByteString; out Tag: TAesBlock);
var A: TAesGcm; IV: TAesBlock;
begin
  Require((Length(Key) = 16) and (Length(Nonce) = 12), 'GCM sizes');
  FillChar(IV, SizeOf(IV), 0);
  Move(Nonce[1], IV, 12);
  A := TAesGcm.Create(Key[1], 128, @IV);
  try
    SetLength(Cipher, Length(Plain));
    A.Encrypt(nil, nil, 0);
    if Length(Aad) > 0 then A.AesGcmAad(Pointer(Aad), Length(Aad));
    if Length(Plain) > 0 then
      A.Encrypt(Pointer(Plain), Pointer(Cipher), Length(Plain));
    // L'override TAesGcm del pin non eredita il default TagLen.
    Require(A.AesGcmFinal(Tag, 16), 'GCM encrypt tag');
  finally A.Free end;
end;

function GcmDecrypt(const Key, Nonce, Aad, Cipher: RawByteString;
  const Tag: TAesBlock; out Plain: RawByteString): Boolean;
var A: TAesGcm; IV, LocalTag: TAesBlock; Tmp: RawByteString;
begin
  Plain := '';
  Result := False;
  Require((Length(Key) = 16) and (Length(Nonce) = 12), 'GCM sizes');
  FillChar(IV, SizeOf(IV), 0);
  Move(Nonce[1], IV, 12);
  LocalTag := Tag;
  A := TAesGcm.Create(Key[1], 128, @IV);
  try
    SetLength(Tmp, Length(Cipher));
    A.Decrypt(nil, nil, 0);
    if Length(Aad) > 0 then A.AesGcmAad(Pointer(Aad), Length(Aad));
    if Length(Cipher) > 0 then
      A.Decrypt(Pointer(Cipher), Pointer(Tmp), Length(Cipher));
    Result := A.AesGcmFinal(LocalTag, 16);
    // Non consegnare il plaintext provvisorio prima della verifica tag.
    if Result then Plain := Tmp
    else if Length(Tmp) > 0 then FillChar(Tmp[1], Length(Tmp), 0);
  finally A.Free end;
end;

procedure GcmKat;
var Key, Nonce, Aad, Data, Cipher, Dec, Altered: RawByteString;
    Tag, WrongTag: TAesBlock;
begin
  Key := FromHex('00000000000000000000000000000000');
  Nonce := FromHex('000000000000000000000000');
  Data := FromHex('00000000000000000000000000000000');
  GcmEncrypt(Key, Nonce, '', Data, Cipher, Tag);
  WriteLn('GCM1_CIPHER ', HexOf(Cipher[1], Length(Cipher)));
  WriteLn('GCM1_TAG ', HexOf(Tag, SizeOf(Tag)));
  Require(GcmDecrypt(Key, Nonce, '', Cipher, Tag, Dec) and
    SameBytes(Dec, Data), 'GCM vector 1 decode');

  Key := FromHex('feffe9928665731c6d6a8f9467308308');
  Nonce := FromHex('cafebabefacedbaddecaf888');
  Aad := FromHex('feedfacedeadbeeffeedfacedeadbeefabaddad2');
  Data := FromHex('d9313225f88406e5a55909c5aff5269a' +
    '86a7a9531534f7da2e4c303d8a318a72' +
    '1c3c0c95956809532fcf0e2449a6b525' +
    'b16aedf5aa0de657ba637b39');
  GcmEncrypt(Key, Nonce, Aad, Data, Cipher, Tag);
  WriteLn('GCM2_CIPHER ', HexOf(Cipher[1], Length(Cipher)));
  WriteLn('GCM2_TAG ', HexOf(Tag, SizeOf(Tag)));
  Require(GcmDecrypt(Key, Nonce, Aad, Cipher, Tag, Dec) and
    SameBytes(Dec, Data), 'GCM vector 2 decode');
  WrongTag := Tag;
  PByte(@WrongTag)^ := PByte(@WrongTag)^ xor 1;
  Require(not GcmDecrypt(Key, Nonce, Aad, Cipher, WrongTag, Dec) and
    (Dec = ''), 'Bad tag accepted');
  Altered := Copy(Cipher, 1, Length(Cipher));
  UniqueString(Altered);
  Altered[1] := AnsiChar(Ord(Altered[1]) xor 1);
  Require(not GcmDecrypt(Key, Nonce, Aad, Altered, Tag, Dec) and
    (Dec = ''), 'Bad ciphertext accepted');
  Altered := Copy(Aad, 1, Length(Aad));
  UniqueString(Altered);
  Altered[1] := AnsiChar(Ord(Altered[1]) xor 1);
  Require(not GcmDecrypt(Key, Nonce, Altered, Cipher, Tag, Dec) and
    (Dec = ''), 'Bad AAD accepted');
  Altered := Copy(Nonce, 1, Length(Nonce));
  UniqueString(Altered);
  Altered[1] := AnsiChar(Ord(Altered[1]) xor 1);
  Require(not GcmDecrypt(Key, Altered, Aad, Cipher, Tag, Dec) and
    (Dec = ''), 'Bad nonce accepted');
  Altered := Copy(Key, 1, Length(Key));
  UniqueString(Altered);
  Altered[1] := AnsiChar(Ord(Altered[1]) xor 1);
  Require(not GcmDecrypt(Altered, Nonce, Aad, Cipher, Tag, Dec) and
    (Dec = ''), 'Bad key accepted');
  WriteLn('NEGATIVE_COUNT 5');
end;

procedure GcmBench(N, Reps: Integer);
var Key, Nonce, Data, Cipher, Dec: RawByteString; Tag: TAesBlock;
    I, J: Integer; T: TPrecisionTimer; Elapsed: QWord;
begin
  // Chiave effimera CSPRNG per processo; nonce contatore univoco per questa
  // chiave e questo processo, non persistere/reimportare. Nessun log key/IV.
  Key := TAesPrng.Main.FillRandom(16);
  SetLength(Nonce, 12);
  FillChar(Nonce[1], 12, 0);
  Data := Payload(N);
  T.Start;
  for I := 1 to Reps do
  begin
    for J := 0 to 3 do Nonce[J+1] := AnsiChar((I shr (8*J)) and 255);
    GcmEncrypt(Key, Nonce, 'lab32-aad', Data, Cipher, Tag);
    Require(GcmDecrypt(Key, Nonce, 'lab32-aad', Cipher, Tag, Dec) and
      SameBytes(Dec, Data), 'GCM bench roundtrip');
  end;
  Elapsed := T.StopInMicroSec;
  WriteLn('BYTES ', N);
  WriteLn('ITERATIONS ', Reps);
  WriteLn('VERIFIED ', Reps);
  WriteLn('ELAPSED_US ', Elapsed);
end;

procedure RandomBench(const Mode: string; N, Reps: Integer);
var P: TAesPrngAbstract; A, B: RawByteString; I, J: Integer;
    NonZero: Boolean; T: TPrecisionTimer;
begin
  // Al pin FillSystemRandom usa <=256 byte dall'OS, poi diffusione
  // Lecuyer. Non chiedere più di 256 byte per chiamata a TSystemPrng.
  Require((N >= 16) and (N <= 256), 'PRNG request bound');
  if Mode = 'system-prng' then P := TSystemPrng.Main
  else P := TAesPrng.Main;
  // Singleton borrowed: non Free. Non esportare i byte casuali.
  A := '';
  T.Start;
  for I := 1 to Reps do
  begin
    B := P.FillRandom(N);
    Require(Length(B) = N, 'PRNG length');
    Require(not SameBytes(A, B), 'Repeated adjacent block');
    NonZero := False;
    for J := 1 to N do if B[J] <> #0 then NonZero := True;
    Require(NonZero, 'All-zero random block');
    A := B;
  end;
  WriteLn('ELAPSED_US ', T.StopInMicroSec);
  WriteLn('BYTES ', N);
  WriteLn('ITERATIONS ', Reps);
  WriteLn('VERIFIED ', Reps);
end;

function VerifyJwt(V: TJwtHS256; const Token: RawUtf8): Boolean;
var C: TJwtContent; Exp, Nbf, NowUnix: Int64;
begin
  V.Verify(Token, C);
  Result := False;
  if C.result <> jwtValid then Exit;
  // Il framework richiede la presenza dei claim, non l'issuer atteso.
  // RFC 7519 exp: now < exp (il pin accetta uguaglianza con tolleranza 0).
  if (C.reg[jrcIssuer] <> ExpectedIssuer) or
     (C.reg[jrcSubject] <> ExpectedSubject) or
     not TryStrToInt64(string(C.reg[jrcExpirationTime]), Exp) or
     not TryStrToInt64(string(C.reg[jrcNotBefore]), Nbf) then Exit;
  NowUnix := UnixTimeUtc;
  Result := (NowUnix < Exp) and (NowUnix >= Nbf);
end;

procedure JwtRun(Reps: Integer);
var V: TJwtHS256; Lines: TStringList; I, J, Count, Accepted: Integer;
    Expect, Actual: Boolean; Token: RawUtf8; T: TPrecisionTimer;
begin
  V := TJwtHS256.Create(JwtKey, 0,
    [jrcIssuer, jrcSubject, jrcAudience, jrcExpirationTime, jrcNotBefore],
    ['lab-audience'], 10);
  try
    V.VerifyTimeToleranceSeconds := 0;
    V.CacheTimeoutSeconds := 0;
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile('tokens.txt');
      Require((Lines.Count > 0) and (Lines.Count <= 32), 'JWT fixture count');
      Count := 0;
      Accepted := 0;
      T.Start;
      for J := 1 to Reps do
        for I := 0 to Lines.Count-1 do
        begin
          Require((Length(Lines[I]) > 2) and (Lines[I][2] = ' ') and
            (Lines[I][1] in ['0','1']), 'JWT fixture format');
          Expect := Lines[I][1] = '1';
          Token := RawUtf8(Copy(Lines[I], 3, MaxInt));
          Actual := VerifyJwt(V, Token);
          Require(Actual = Expect, 'JWT policy mismatch');
          Inc(Count);
          if Actual then Inc(Accepted);
        end;
      WriteLn('ELAPSED_US ', T.StopInMicroSec);
      WriteLn('VERIFIED ', Count);
      WriteLn('ACCEPTED ', Accepted);
    finally Lines.Free end;
  finally V.Free end;
end;

type
  TCryptoTests=class(TSynTestCase)
  published
    procedure KnownAnswers;
    procedure AuthenticatedEncryption;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Crypto;
  end;
procedure TCryptoTests.KnownAnswers;
var K:RawByteString; H:TSha256Digest;
begin
  Check(LowerCase(string(Sha256('abc')))='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad','SHA256 abc');
  SetLength(K,20); FillChar(K[1],20,$0b);
  HmacSha256(K,'Hi There',H);
  Check(LowerCase(string(Sha256DigestToString(H)))='b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7','RFC 4231 HMAC');
end;
procedure TCryptoTests.AuthenticatedEncryption;
var K,N,P,C,D:RawByteString; Tag:TAesBlock;
begin
  K:=FromHex('00000000000000000000000000000000');
  N:=FromHex('000000000000000000000000');
  P:=K;
  GcmEncrypt(K,N,'',P,C,Tag);
  Check(HexOf(C[1],Length(C))='0388dace60b6a392f328c2b971b2fe78','GCM ciphertext');
  Check(HexOf(Tag,SizeOf(Tag))='ab6e47d42cec13bdf53a67b21257bddf','GCM tag');
  Check(GcmDecrypt(K,N,'',C,Tag,D) and SameBytes(D,P),'Roundtrip');
  GcmKat;
  Check(True,'Negative authentication vectors completed');
end;
procedure TLabSuite.Crypto;
begin AddCase(TCryptoTests) end;

var N, Reps: Integer; Mode: string;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 32 - crypto'); Exit end;
  ExitCode := 2;
  if (ParamCount = 3) and TryStrToInt(ParamStr(2), N) and
     TryStrToInt(ParamStr(3), Reps) and (N >= 0) and (N <= 1048576) and
     (Reps >= 1) and (Reps <= 100000) and
     (Int64(N)*Reps <= 268435456) then
  try
    Mode := ParamStr(1);
    if (Mode = 'sha256') or (Mode = 'sha512') or (Mode = 'hmac') then
      Hashes(Mode, N, Reps)
    else if Mode = 'hmac-kat' then HmacKat
    else if Mode = 'gcm-kat' then GcmKat
    else if Mode = 'gcm' then GcmBench(N, Reps)
    else if (Mode = 'aes-prng') or (Mode = 'system-prng') then RandomBench(Mode, N, Reps)
    else if Mode = 'jwt' then JwtRun(Reps)
    else Halt(2);
    WriteLn('PASS Lab 32');
    ExitCode := 0;
  except on E: Exception do
    // Un'eccezione di libreria potrebbe includere token o dati: solo classe.
    begin WriteLn(StdErr, 'FAIL Lab 32: ', E.ClassName); ExitCode := 1 end;
  end;
end.
