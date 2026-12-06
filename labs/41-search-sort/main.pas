program Lab41SearchSort;
{$mode delphi}{$H+}
uses cthreads, SysUtils, mormot.core.base, mormot.core.test;

type
  TSearchSortTests = class(TSynTestCase)
  published
    procedure SearchAndSort;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Algorithms;
  end;

// Independent oracle: insertion sort for small fixtures, not benchmarking.
procedure ReferenceSort(var A: TIntegerDynArray);
var I,J,V: Integer;
begin
  for I := 1 to High(A) do begin
    V := A[I]; J := I;
    while J > 0 do begin
      if A[J-1] <= V then Break;
      A[J] := A[J-1]; Dec(J);
    end;
    A[J] := V;
  end;
end;

function LinearFind(const A: TIntegerDynArray; K: Integer): PtrInt;
var I: PtrInt;
begin
  for I := 0 to High(A) do
    if A[I] = K then Exit(I);
  Result := -1;
end;

procedure TSearchSortTests.SearchAndSort;
const Sizes: array[0..4] of Integer = (0,1,2,17,255);
var A,B: TIntegerDynArray; N,Pattern,I,K,S: Integer; P,Q: PtrInt;
begin
  for S := Low(Sizes) to High(Sizes) do begin
    N := Sizes[S];
    for Pattern := 0 to 4 do begin
      SetLength(A,N);
      for I := 0 to High(A) do
        case Pattern of
          0: A[I] := I;
          1: A[I] := N-I;
          2: A[I] := (I*7919 mod 31)-15;
          3: A[I] := -7;
          4: if Odd(I) then A[I] := High(Integer) else A[I] := Low(Integer);
        end;
      B := Copy(A,0,Length(A));
      ReferenceSort(B);
      if Length(A)>1 then QuickSortInteger(A);
      Check(Length(A)=Length(B),'same cardinality');
      for I := 0 to High(A) do Check(A[I]=B[I],'same sorted multiset');
      for K := -18 to 18 do begin
        P := FastFindIntegerSorted(A,K); Q := LinearFind(B,K);
        Check((P<0)=(Q<0),'hit/miss parity');
        if P>=0 then begin
          Check(P<Length(A),'valid index');
          if P<Length(A) then Check(A[P]=K,'matched key');
        end;
      end;
    end;
  end;
end;

procedure TLabSuite.Algorithms;
begin AddCase(TSearchSortTests) end;

begin TLabSuite.RunAsConsole('Lab 41 - search and sort') end.
