program Lab30bResidentIdentity;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, Classes, mormot.core.base, mormot.core.data,
  mormot.core.collections, mormot.core.perf, mormot.core.test, lab.native.runner;

type
  // Oggetto di dominio volatile: identità e valore immutabili in questo spike.
  TResident = class
  private
    FId: Int64;
    FValue: Integer;
  public
    constructor Create(Id: Int64; Value: Integer);
    destructor Destroy; override;
    property Id: Int64 read FId;
    property Value: Integer read FValue;
  end;

  // Un solo owner; entrambi gli indici sono non proprietari.
  // Scope single-thread, append-only; nessuna eviction o persistenza.
  TIdentityMap = class
  private
    FOwner: TSynObjectList;
    FIndices: IKeyValue<Int64, Integer>;
    FRefs: IKeyValue<Int64, TResident>;
    FDirect: Boolean;
  public
    constructor Create(Direct: Boolean; Capacity: Integer);
    destructor Destroy; override;
    function Find(Id: Int64): TResident;
    function GetOrAdd(Id: Int64; Value: Integer): TResident;
    function Count: Integer;
  end;

var Destroyed: Integer;

procedure Check(Condition: Boolean; const Msg: string);
begin
  if not Condition then raise Exception.Create(Msg);
end;

constructor TResident.Create(Id: Int64; Value: Integer);
begin
  inherited Create;
  FId := Id;
  FValue := Value;
end;

destructor TResident.Destroy;
begin
  Inc(Destroyed);
  inherited Destroy;
end;

constructor TIdentityMap.Create(Direct: Boolean; Capacity: Integer);
begin
  inherited Create;
  FDirect := Direct;
  FOwner := TSynObjectList.Create(True);
  if Direct then
  begin
    // Valori borrowed: il dizionario non finalizza gli oggetti dell'owner.
    FRefs := Collections.NewPlainKeyValue<Int64, TResident>([kvoValueNoFinalize]);
    FRefs.Capacity := Capacity;
  end
  else
  begin
    FIndices := Collections.NewKeyValue<Int64, Integer>;
    FIndices.Capacity := Capacity;
  end;
end;

destructor TIdentityMap.Destroy;
begin
  FRefs := nil;
  FIndices := nil;
  FOwner.Free;
  inherited Destroy;
end;

function TIdentityMap.Count: Integer;
begin
  Result := FOwner.Count;
end;

function TIdentityMap.Find(Id: Int64): TResident;
var I: Integer;
begin
  Result := nil;
  if FDirect then
  begin
    if not FRefs.TryGetValue(Id, Result) then Result := nil;
  end
  else if FIndices.TryGetValue(Id, I) then
    Result := TResident(FOwner[I]);
end;

function TIdentityMap.GetOrAdd(Id: Int64; Value: Integer): TResident;
begin
  Check(Id > 0, 'Invalid identity');
  Result := Find(Id);
  if Result <> nil then
  begin
    Check(Result.Value = Value, 'Conflicting identity');
    Exit;
  end;
  Result := TResident.Create(Id, Value);
  try
    FOwner.Add(Result);
  except
    Result.Free;
    raise;
  end;
  // Se Add dell'indice solleva, il chiamante abortisce l'intero scope.
  // Non promettiamo recovery da OOM/commit parziale del contenitore.
  if FDirect then FRefs.Add(Id, Result)
  else FIndices.Add(Id, FOwner.Count - 1);
end;

function Key(I: Integer): Int64;
begin
  // Identificatori non contigui e maggiori di High(Integer).
  Result := Int64(10000000000) + Int64(I) * 1009;
end;

function Val(I: Integer): Integer;
begin
  Result := I mod 997;
end;

function Rss: Int64;
var L: TStringList; S: string; P: Integer;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile('/proc/self/status');
    L.NameValueSeparator := ':';
    S := Trim(L.Values['VmRSS']);
    P := Pos(' ', S);
    Check(P > 0, 'VmRSS unavailable');
    Result := StrToInt64(Copy(S, 1, P - 1));
  finally L.Free end;
end;

procedure RunIdentityWorkload(Direct: Boolean; N: Integer);
var M: TIdentityMap; E, F: TResident; I, J: Integer;
    T: TPrecisionTimer; BuildUs, LookupUs, FreeUs: Int64;
    BeforeRss, AfterRss, Sum: Int64; Conflict: Boolean;
begin
  Destroyed := 0;
  BeforeRss := Rss;
  T.Start;
  M := TIdentityMap.Create(Direct, N);
  try
    for I := 1 to N do M.GetOrAdd(Key(I), Val(I));
    BuildUs := T.StopInMicroSec;
    Check(M.Count = N, 'Count');
    Sum := 0;
    T.Start;
    // Una coppia hit/miss per ID. Percorso permutato per la matrice 10^k.
    for I := 0 to N - 1 do
    begin
      J := Integer((Int64(I) * 7919) mod N) + 1;
      E := M.Find(Key(J));
      Check(E <> nil, 'Missing ID');
      Check((E.Id = Key(J)) and (E.Value = Val(J)), 'Wrong object');
      Inc(Sum, E.Value);
      Check(M.Find(Key(J) + 1) = nil, 'Unexpected hit');
    end;
    LookupUs := T.StopInMicroSec;
    E := M.Find(Key(1));
    F := M.GetOrAdd(Key(1), Val(1));
    Check(E = F, 'Reference identity lost');
    Conflict := False;
    try M.GetOrAdd(Key(1), Val(1) + 1)
    except on Ex: Exception do
      begin Check(Ex.Message = 'Conflicting identity', 'Wrong conflict'); Conflict := True end
    end;
    Check(Conflict and (M.Count = N) and (M.Find(Key(1)) = E), 'Conflict policy');
    Check(Destroyed = 0, 'Premature destruction');
    AfterRss := Rss;
  finally
    T.Start;
    M.Free;
    FreeUs := T.StopInMicroSec;
  end;
  Check(Destroyed = N, 'Object lifetime');
  WriteLn('COUNT ', N);
  WriteLn('CHECKSUM ', Sum);
  WriteLn('BUILD_US ', BuildUs);
  WriteLn('LOOKUP_US ', LookupUs);
  WriteLn('FREE_US ', FreeUs);
  WriteLn('RSS_DELTA_KIB ', AfterRss - BeforeRss);
  WriteLn('DESTROYED ', Destroyed);
end;

procedure Scope;
var A, B: TIdentityMap; E, F: TResident;
begin
  Destroyed := 0;
  A := TIdentityMap.Create(False, 1);
  try
    B := TIdentityMap.Create(True, 1);
    try
      E := A.GetOrAdd(Key(1), 1);
      F := B.GetOrAdd(Key(1), 2);
      Check((E <> F) and (E = A.Find(Key(1))) and (F = B.Find(Key(1))),
        'Identity must be scope-local');
    finally B.Free end;
    Check(Destroyed = 1, 'Scope B lifetime');
    Check((A.Find(Key(1)) = E) and (E.Value = 1), 'Scope A changed');
  finally A.Free end;
  Check(Destroyed = 2, 'Scope A lifetime');
  WriteLn('DESTROYED ', Destroyed);
end;

type
  TIdentityTests = class(TSynTestCase)
  published
    procedure IndexOwner;
    procedure BorrowedReferenceOwner;
    procedure ScopeIsolation;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Identity;
  end;

procedure TIdentityTests.IndexOwner;
begin
  RunIdentityWorkload(False, 1);
  Self.Check(Destroyed = 1, 'Singleton destroyed');
  RunIdentityWorkload(False, 1000);
  Self.Check(Destroyed = 1000, 'All indexed residents destroyed');
end;

procedure TIdentityTests.BorrowedReferenceOwner;
begin
  RunIdentityWorkload(True, 1);
  Self.Check(Destroyed = 1, 'Singleton destroyed');
  RunIdentityWorkload(True, 1000);
  Self.Check(Destroyed = 1000, 'All direct residents destroyed');
end;

procedure TIdentityTests.ScopeIsolation;
begin
  Scope;
  Self.Check(Destroyed = 2, 'Independent owners destroyed');
end;

procedure TLabSuite.Identity;
begin
  AddCase(TIdentityTests);
end;

var N: Integer; Mode: string;
begin
  if (ParamCount = 1) and (ParamStr(1) = 'test') then
  begin
    RunNativeSuite(TLabSuite, 'Lab 30b - native regression');
    Exit;
  end;
  ExitCode := 2;
  try
    Mode := ParamStr(1);
    if (ParamCount = 1) and (Mode = 'scope') then Scope
    else if (ParamCount = 2) and TryStrToInt(ParamStr(2), N) and
      ((N = 1) or (N = 1000) or (N = 10000) or (N = 100000) or (N = 1000000)) then
    begin
      if (Mode <> 'index') and (Mode <> 'ref') then Halt(2);
      RunIdentityWorkload(Mode = 'ref', N)
    end
    else Halt(2);
    WriteLn('PASS Lab 30B');
    ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode := 1 end;
  end;
end.
