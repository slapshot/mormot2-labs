program Lab43PriorityQueue;
{$mode delphi}{$H+}
uses cthreads, SysUtils, mormot.core.base, mormot.core.test, lab.priority.heap;

type
  THeapTests = class(TSynTestCase)
  published
    procedure CapacityAndOrder;
    procedure InterleavedOperations;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Algorithms;
  end;

procedure THeapTests.CapacityAndOrder;
var H: TMinHeap; A: TIntegerDynArray; I,V: Integer;
begin
  H := TMinHeap.Create(257);
  try
    Check(not H.TryPop(V),'empty'); Check(not H.TryPeek(V),'empty peek');
    SetLength(A,257);
    for I := 0 to High(A) do begin
      A[I] := (I*7919 mod 71)-35;
      Check(H.TryPush(A[I]),'accepted');
    end;
    Check(not H.TryPush(-999),'bounded'); Check(H.Count=Length(A),'count');
    QuickSortInteger(A);
    for I := 0 to High(A) do begin
      Check(H.TryPeek(V),'peek'); Check(V=A[I],'peek minimum');
      Check(H.TryPop(V),'pop'); Check(V=A[I],'same sorted multiset');
    end;
    Check(not H.TryPop(V),'empty after drain');
  finally H.Free end;
end;

procedure THeapTests.InterleavedOperations;
var H: TMinHeap; A: array[0..63] of Integer; N,I,J,M,V,K: Integer;
begin
  H := TMinHeap.Create(Length(A));
  try
    N := 0;
    for I := 0 to 4095 do begin
      if (N=0) or ((N<Length(A)) and (I mod 5<3)) then begin
        K := (I*7919 mod 127)-63;
        Check(H.TryPush(K),'push'); A[N] := K; Inc(N);
      end else begin
        M := 0;
        for J := 1 to N-1 do if A[J]<A[M] then M := J;
        Check(H.TryPop(V),'pop'); Check(V=A[M],'linear oracle');
        Dec(N); A[M] := A[N];
      end;
      Check(H.Count=N,'cardinality invariant');
    end;
  finally H.Free end;
  H := TMinHeap.Create(0);
  try Check(not H.TryPush(1),'zero capacity') finally H.Free end;
end;

procedure TLabSuite.Algorithms;
begin AddCase(THeapTests) end;

begin TLabSuite.RunAsConsole('Lab 43 - priority queue') end.
