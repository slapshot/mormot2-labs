program Lab42OrderedIndex;
{$mode delphi}{$H+}
uses cthreads, SysUtils, mormot.core.base, mormot.core.rtti,
  mormot.core.data, mormot.core.test;

type
  TIndexTests = class(TSynTestCase)
  published
    procedure IndirectOrdering;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Algorithms;
  end;

procedure TIndexTests.IndirectOrdering;
var A,Original,Index: TIntegerDynArray; Seen: array of Boolean;
    D: TDynArray; I,K: Integer; P: PtrInt;
begin
  SetLength(A,257);
  for I := 0 to High(A) do A[I] := (I*131 mod 257)-128;
  Original := Copy(A,0,Length(A));
  D.Init(TypeInfo(TIntegerDynArray),A);
  D.CreateOrderedIndex(Index,SortDynArrayInteger);
  Check(Length(Index)=Length(A),'index cardinality');
  SetLength(Seen,Length(A));
  for I := 0 to High(Index) do begin
    P := Index[I];
    Check((P>=0) and (P<Length(A)),'valid index');
    if (P<0) or (P>=Length(A)) then Exit;
    Check(not Seen[P],'permutation'); Seen[P] := True;
    if I>0 then Check(A[Index[I-1]]<=A[P],'ordered view');
  end;
  for I := 0 to High(A) do begin
    Check(A[I]=Original[I],'physical storage unchanged');
    Check(Seen[I],'all elements indexed');
  end;
  for K := -130 to 130 do begin
    P := D.Find(K,Index,SortDynArrayInteger);
    Check((P>=0)=((K>=-128) and (K<=128)),'hit/miss');
    if P>=0 then begin
      Check(P<Length(A),'physical index bounds');
      if P<Length(A) then Check(A[P]=K,'correct key');
    end;
  end;
  // Do not reuse a stale index after a mutation.
  A[0] := 999;
  Index := nil;
  D.CreateOrderedIndex(Index,SortDynArrayInteger);
  K := 999; P := D.Find(K,Index,SortDynArrayInteger);
  Check(P=0,'index rebuilt after mutation');
end;

procedure TLabSuite.Algorithms;
begin AddCase(TIndexTests) end;

begin TLabSuite.RunAsConsole('Lab 42 - ordered index') end.
