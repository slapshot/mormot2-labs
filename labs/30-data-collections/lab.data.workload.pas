unit lab.data.workload;
{$mode delphi}{$H+}
interface

// Contratto CLI: fixture deterministica, single thread, nessun DB o HTTP.
// True solo dopo verifica degli invarianti e rilascio degli owner.
function RunScenario(const Mode: string; N: Integer): Boolean;

implementation

uses
  Classes, SysUtils, Generics.Collections,
  mormot.core.base, mormot.core.os, mormot.core.datetime, mormot.core.perf,
  mormot.core.text, mormot.core.rtti, mormot.core.data,
  mormot.core.collections, mormot.core.unicode;

type
  TSample = record
    Id, Value: Integer;
  end;
  TSampleArray = array of TSample;

  // Contatore di distruzione didattico, single thread, non un servizio globale.
  TResident = class
  private
    FData: TSample;
  public
    constructor Create(const Data: TSample);
    destructor Destroy; override;
    property Data: TSample read FData;
  end;

  // L'owner detiene gli oggetti, il dizionario conserva solo indici.
  // Le referenze restituite sono borrowed fino a Destroy. Nessuna eviction
  // o concorrenza in questo laboratorio: il Lab38 studierà quei contratti.
  TIdentityMap = class
  private
    FObjects: TSynObjectList;
    FIndex: IKeyValue<Integer, Integer>;
  public
    constructor Create;
    destructor Destroy; override;
    function GetOrAdd(const Data: TSample): TResident;
    function Find(Id: Integer): TResident;
    function Count: Integer;
  end;

var Destroyed: Integer;

procedure Require(Condition: Boolean; const MessageText: string);
begin
  if not Condition then
    raise Exception.Create(MessageText);
end;

function Sample(Id: Integer): TSample;
begin
  Result.Id := Id;
  Result.Value := Id mod 997;
end;

function KeyAt(I, N: Integer): Integer;
begin
  // Rotazione dell'ordine, senza RNG e senza overflow a un milione.
  Result := Integer((Int64(I) * 7919) mod N) + 1;
end;

procedure Memory(const LabelText: string);
var L: TStringList; S: string; I: Integer;
begin
  // /proc/self: RSS/HWM sono memoria residente del processo, non heap
  // logico né PSS. Il probe è fuori dal timer e non esporta path/PID.
  L := TStringList.Create;
  try
    L.LoadFromFile('/proc/self/status');
    L.NameValueSeparator := ':';
    S := Trim(L.Values['VmRSS']);
    I := Pos(' ', S);
    Require(I > 0, 'Missing VmRSS');
    WriteLn(LabelText, '_RSS_KIB ', StrToInt(Copy(S, 1, I - 1)));
    S := Trim(L.Values['VmHWM']);
    I := Pos(' ', S);
    Require(I > 0, 'Missing VmHWM');
    WriteLn(LabelText, '_HWM_KIB ', StrToInt(Copy(S, 1, I - 1)));
  finally L.Free end;
end;

constructor TResident.Create(const Data: TSample);
begin
  inherited Create;
  FData := Data;
end;

destructor TResident.Destroy;
begin
  Inc(Destroyed);
  inherited Destroy;
end;

constructor TIdentityMap.Create;
begin
  inherited Create;
  FObjects := TSynObjectList.Create(True);
  FIndex := Collections.NewKeyValue<Integer, Integer>;
end;

destructor TIdentityMap.Destroy;
begin
  FIndex := nil;
  FObjects.Free;
  inherited Destroy;
end;

function TIdentityMap.Find(Id: Integer): TResident;
var Index: Integer;
begin
  if FIndex.TryGetValue(Id, Index) then
    Result := TResident(FObjects[Index])
  else
    Result := nil;
end;

function TIdentityMap.GetOrAdd(const Data: TSample): TResident;
begin
  Result := Find(Data.Id);
  if Result <> nil then
  begin
    Require(Result.Data.Value = Data.Value, 'Conflicting identity');
    Exit;
  end;
  Result := TResident.Create(Data);
  try
    FObjects.Add(Result);
  except
    Result.Free;
    raise;
  end;
  // Ownership già acquisita dalla lista; rollback in caso di errore indice.
  try
    FIndex.Add(Data.Id, FObjects.Count - 1);
  except
    FObjects.Delete(FObjects.Count - 1);
    raise;
  end;
end;

function TIdentityMap.Count: Integer;
begin
  Result := FObjects.Count;
end;

procedure ListScenario(const Mode: string; N: Integer);
var A: TIntegerDynArray; D: TDynArray; L: IList<Integer>;
    R: TList<Integer>; I, K, C, Capacity: Integer; S: QWord;
    Timer: TPrecisionTimer; BuildUs, SortUs, ReadUs, FreeUs: QWord;
begin
  R := nil;
  L := nil;
  C := 0;
  Memory('BEFORE');
  Timer.Start;
  try
    if Mode = 'dyn-list' then
    begin
      D.Init(TypeInfo(TIntegerDynArray), A, @C);
      D.Capacity := N;
      for I := N downto 1 do D.Add(I);
      Capacity := D.Capacity;
    end
    else if Mode = 'generic-list' then
    begin
      L := Collections.NewList<Integer>;
      L.Capacity := N;
      for I := N downto 1 do L.Add(I);
      Capacity := L.Capacity;
    end
    else
    begin
      R := TList<Integer>.Create;
      R.Capacity := N;
      for I := N downto 1 do R.Add(I);
      Capacity := R.Capacity;
    end;
    BuildUs := Timer.StopInMicroSec;
    Timer.Start;
    if Mode = 'dyn-list' then
      D.Sort(SortDynArrayInteger)
    else if Mode = 'generic-list' then
      L.Sort(SortDynArrayInteger)
    else R.Sort;
    SortUs := Timer.StopInMicroSec;
    S := 0;
    Timer.Start;
    for I := 0 to N - 1 do
    begin
      if Mode = 'dyn-list' then K := A[I]
      else if Mode = 'generic-list' then K := L[I]
      else K := R[I];
      Require(K = I + 1, 'Sort/order mismatch');
      Inc(S, K);
    end;
    ReadUs := Timer.StopInMicroSec;
    if Mode = 'dyn-list' then
    begin
      Require(D.Count = N, 'Dynamic count');
      K := N;
      Require(D.Find(K, SortDynArrayInteger) = N - 1, 'Binary search hit');
      K := N + 1;
      Require(D.Find(K, SortDynArrayInteger) = -1, 'Binary search miss');
    end
    else if Mode = 'generic-list' then Require(L.Count = N, 'List count')
    else Require(R.Count = N, 'RTL list count');
    Memory('AFTER');
  finally
    Timer.Start;
    R.Free;
    L := nil;
    SetLength(A, 0); // wrapper borrowed; backing array resta unico owner
    FreeUs := Timer.StopInMicroSec;
  end;
  WriteLn('COUNT ', N);
  WriteLn('CAPACITY ', Capacity);
  WriteLn('LOGICAL_BYTES ', Int64(N) * SizeOf(Integer));
  WriteLn('CHECKSUM ', S);
  WriteLn('BUILD_US ', BuildUs);
  WriteLn('SORT_US ', SortUs);
  WriteLn('READ_US ', ReadUs);
  WriteLn('FREE_US ', FreeUs);
end;

procedure HashScenario(const Mode: string; N: Integer);
var A: TIntegerDynArray; H: TDynArrayHashed; M: IKeyValue<Integer, Integer>;
    R: TDictionary<Integer, Integer>;
    C, I, K, V: Integer; Index: PtrInt; Added, Found: Boolean;
    Timer: TPrecisionTimer; BuildUs, ReadUs, FreeUs: QWord; S: QWord;
begin
  C := 0;
  R := nil;
  M := nil;
  Memory('BEFORE');
  Timer.Start;
  try
    if (Mode = 'hashed') or (Mode = 'hashed-grow') then
    begin
      H.Init(TypeInfo(TIntegerDynArray), A, nil, nil, nil, @C);
      if Mode = 'hashed' then H.Capacity := N;
      for I := N downto 1 do
      begin
        Index := H.FindHashedForAdding(I, Added);
        Require(Added, 'Duplicate insertion');
        A[Index] := I; // il nuovo slot è VOID, il wrapper non copia I
      end;
    end
    else if Mode = 'dictionary' then
    begin
      M := Collections.NewKeyValue<Integer, Integer>;
      for I := N downto 1 do M.Add(I, I);
    end
    else
    begin
      R := TDictionary<Integer, Integer>.Create;
      for I := N downto 1 do R.Add(I, I);
    end;
    BuildUs := Timer.StopInMicroSec;
    S := 0;
    Timer.Start;
    // Una coppia hit/miss per ID: stesso lavoro semantico per ogni indice.
    for I := 0 to N - 1 do
    begin
      K := KeyAt(I, N);
      if (Mode = 'hashed') or (Mode = 'hashed-grow') then
      begin
        Index := H.FindHashed(K);
        Found := Index >= 0;
        if Found then V := A[Index];
      end
      else if Mode = 'dictionary' then Found := M.TryGetValue(K, V)
      else Found := R.TryGetValue(K, V);
      Require(Found and (V = K), 'Lookup hit');
      Inc(S, V);
      K := K + N;
      if (Mode = 'hashed') or (Mode = 'hashed-grow') then Found := H.FindHashed(K) >= 0
      else if Mode = 'dictionary' then Found := M.TryGetValue(K, V)
      else Found := R.TryGetValue(K, V);
      Require(not Found, 'Lookup miss');
    end;
    ReadUs := Timer.StopInMicroSec;
    // Mutazioni fuori dalla misura: duplicato, cancellazione, reinserimento.
    K := N;
    if (Mode = 'hashed') or (Mode = 'hashed-grow') then
    begin
      Index := H.FindHashedForAdding(K, Added);
      Require((not Added) and (Index >= 0), 'Duplicate hash');
      Require(H.FindHashedAndDelete(K) >= 0, 'Hash delete');
      Require(H.FindHashed(K) < 0, 'Hash stale');
      Index := H.FindHashedForAdding(K, Added);
      Require(Added, 'Hash reinsert');
      A[Index] := K;
      H.ForceReHash;
      Require((H.Count = N) and (H.FindHashed(K) >= 0), 'Rehash count');
      WriteLn('CAPACITY ', H.Capacity);
    end
    else if Mode = 'dictionary' then
    begin
      Require(not M.TryAdd(K, -1), 'Duplicate dictionary');
      M[K] := -1;
      Require(M.TryGetValue(K, V) and (V = -1), 'Update dictionary');
      Require(M.Remove(K), 'Delete dictionary');
      Require(not M.ContainsKey(K), 'Stale dictionary');
      M.Add(K, K);
      Require(M.Count = N, 'Dictionary count');
      WriteLn('CAPACITY ', M.Capacity);
    end
    else
    begin
      Require(R.ContainsKey(K), 'RTL duplicate lookup');
      R[K] := -1;
      Require(R.TryGetValue(K, V) and (V = -1), 'RTL update');
      R.Remove(K);
      Require(not R.ContainsKey(K), 'RTL stale');
      R.Add(K, K);
      Require(R.Count = N, 'RTL dictionary count');
      // Capacity RTL non necessaria per l'oracle: non inferire dimensione.
      WriteLn('CAPACITY -1');
    end;
    Memory('AFTER');
  finally
    Timer.Start;
    R.Free;
    M := nil;
    SetLength(A, 0);
    FreeUs := Timer.StopInMicroSec;
  end;
  WriteLn('COUNT ', N);
  // Solo byte delle chiavi; i dizionari materializzano anche i valori.
  WriteLn('LOGICAL_BYTES ', Int64(N) * SizeOf(Integer));
  WriteLn('CHECKSUM ', S);
  WriteLn('BUILD_US ', BuildUs);
  WriteLn('READ_US ', ReadUs);
  WriteLn('FREE_US ', FreeUs);
end;

procedure ResidentScenario(const Mode: string; N: Integer);
var A: TSampleArray; O: TSynObjectList; Map: TIdentityMap;
    I, K: Integer; E: TResident; D: TSample;
    Timer: TPrecisionTimer; BuildUs, ReadUs, RandomUs, FreeUs, S, R: QWord;
    Conflict: Boolean;
begin
  Destroyed := 0;
  O := nil;
  Map := nil;
  Memory('BEFORE');
  Timer.Start;
  try
    if Mode = 'records' then
    begin
      SetLength(A, N);
      for I := 1 to N do A[I - 1] := Sample(I);
    end
    else if Mode = 'objects' then
    begin
      O := TSynObjectList.Create(True);
      for I := 1 to N do
      begin
        E := TResident.Create(Sample(I));
        try O.Add(E) except E.Free; raise end;
      end;
    end
    else
    begin
      Map := TIdentityMap.Create;
      for I := 1 to N do Map.GetOrAdd(Sample(I));
    end;
    BuildUs := Timer.StopInMicroSec;
    S := 0;
    Timer.Start;
    for I := 1 to N do
    begin
      if Mode = 'records' then D := A[I - 1]
      else if Mode = 'objects' then D := TResident(O[I - 1]).Data
      else D := Map.Find(I).Data;
      Require((D.Id = I) and (D.Value = I mod 997), 'Resident scan');
      Inc(S, D.Value);
    end;
    ReadUs := Timer.StopInMicroSec;
    R := 0;
    Timer.Start;
    for I := 0 to N - 1 do
    begin
      K := KeyAt(I, N);
      if Mode = 'records' then D := A[K - 1]
      else if Mode = 'objects' then D := TResident(O[K - 1]).Data
      else D := Map.Find(K).Data;
      Require((D.Id = K) and (D.Value = K mod 997), 'Resident indexed lookup');
      Inc(R, D.Value);
    end;
    RandomUs := Timer.StopInMicroSec;
    if Map <> nil then
    begin
      E := Map.Find(1);
      Require((E <> nil) and (E = Map.GetOrAdd(Sample(1))), 'Identity lost');
      Require(Map.Find(N + 1) = nil, 'Missing identity');
      D := Sample(1);
      Inc(D.Value);
      Conflict := False;
      try Map.GetOrAdd(D)
      except on Ex: Exception do
        begin
          Require(Ex.Message = 'Conflicting identity', 'Unexpected conflict');
          Conflict := True;
        end
      end;
      Require(Conflict and (Map.Count = N), 'Duplicate identity policy');
      Require(E = Map.Find(1), 'Identity changed after conflict');
    end;
    Memory('AFTER');
  finally
    Timer.Start;
    Map.Free;
    O.Free;
    SetLength(A, 0);
    FreeUs := Timer.StopInMicroSec;
  end;
  if Mode = 'records' then Require(Destroyed = 0, 'Unexpected object')
  else Require(Destroyed = N, 'Object lifetime');
  WriteLn('COUNT ', N);
  WriteLn('LOGICAL_BYTES ', Int64(N) * SizeOf(TSample));
  WriteLn('CHECKSUM ', S);
  WriteLn('RANDOM_CHECKSUM ', R);
  WriteLn('DESTROYED ', Destroyed);
  WriteLn('BUILD_US ', BuildUs);
  WriteLn('READ_US ', ReadUs);
  WriteLn('RANDOM_US ', RandomUs);
  WriteLn('FREE_US ', FreeUs);
end;

function Bytes(const Hex: string): RawByteString;
var I: Integer;
begin
  SetLength(Result, Length(Hex) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(StrToInt('$' + Copy(Hex, 2 * I - 1, 2)));
end;

procedure UnicodeScenario(N: Integer);
const
  // Byte espliciti, indipendenti dalla codepage del file sorgente.
  Hex: array[0..11] of string = ('41', 'c3a9', 'ceb1', 'e4b8ad',
    'f09f9880', '65cc81', '410042', 'c080', 'eda080', 'f09f98',
    'f4908080', '80');
var I, J: Integer; B: RawByteString; U, Back: RawUtf8;
    W: UnicodeString; Valid, NotVoid: Boolean; S: QWord; Timer: TPrecisionTimer;
begin
  // Verifica per ciascun fixture: RFC 3629 e policy testo senza NUL
  // sono distinti. Il risultato di IsValidUtf8 su NUL è osservativo.
  for I := Low(Hex) to High(Hex) do
  begin
    B := Bytes(Hex[I]);
    Valid := IsValidUtf8(B);
    NotVoid := IsValidUtf8NotVoid(B);
    WriteLn('UTF8 ', I, ' ', Ord(Valid), ' ', Ord(NotVoid));
    if I <> 6 then Require(Valid = (I < 6), 'UTF-8 validity');
    Require(NotVoid = (I < 6), 'UTF-8 text policy');
    if I < 6 then
    begin
      SetLength(U, Length(B));
      Move(B[1], U[1], Length(B)); // copia byte, niente conversione Ansi
      W := Utf8DecodeToUnicodeString(U);
      Back := UnicodeStringToUtf8(W);
      Require(Back = U, 'UTF-8 round trip');
      WriteLn('ROUNDTRIP ', I, ' ', Length(U), ' ', Length(W));
    end;
  end;
  B := Bytes('c3a9ceb1e4b8adf09f988065cc81');
  SetLength(U, Length(B));
  Move(B[1], U[1], Length(B));
  S := 0;
  Timer.Start;
  for J := 1 to N do
  begin
    W := Utf8DecodeToUnicodeString(U);
    Back := UnicodeStringToUtf8(W);
    Require(Back = U, 'UTF-8 conversion mismatch');
    Inc(S, Length(Back));
  end;
  WriteLn('READ_US ', Timer.StopInMicroSec);
  WriteLn('COUNT ', N);
  WriteLn('CHECKSUM ', S);
end;

function RunScenario(const Mode: string; N: Integer): Boolean;
begin
  Result := True;
  if (Mode = 'dyn-list') or (Mode = 'generic-list') or (Mode = 'rtl-list') then
    ListScenario(Mode, N)
  else if (Mode = 'hashed') or (Mode = 'hashed-grow') or
          (Mode = 'dictionary') or (Mode = 'rtl-dictionary') then
    HashScenario(Mode, N)
  else if (Mode = 'records') or (Mode = 'objects') or (Mode = 'identity') then
    ResidentScenario(Mode, N)
  else if Mode = 'unicode' then UnicodeScenario(N)
  else Result := False;
end;

end.
