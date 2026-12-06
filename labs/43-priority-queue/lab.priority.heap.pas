unit lab.priority.heap;
{$mode delphi}{$H+}
interface
uses SysUtils;

type
  // Sole owner of the bounded buffer; no per-item object allocations.
  // Not thread-safe: synchronization belongs to the caller.
  TMinHeap = class
  private
    FItems: array of Integer;
    FCount: Integer;
  public
    constructor Create(ACapacity: Integer);
    function TryPush(AValue: Integer): Boolean;
    function TryPop(out AValue: Integer): Boolean;
    function TryPeek(out AValue: Integer): Boolean;
    property Count: Integer read FCount;
  end;

implementation
constructor TMinHeap.Create(ACapacity: Integer);
begin
  inherited Create;
  if ACapacity<0 then raise ERangeError.Create('Negative capacity');
  SetLength(FItems,ACapacity);
end;

function TMinHeap.TryPush(AValue: Integer): Boolean;
var I,P: Integer;
begin
  Result := FCount<Length(FItems);
  if not Result then Exit;
  I := FCount; Inc(FCount);
  while I>0 do begin
    P := (I-1) div 2;
    if FItems[P]<=AValue then Break;
    FItems[I] := FItems[P]; I := P;
  end;
  FItems[I] := AValue;
end;

function TMinHeap.TryPeek(out AValue: Integer): Boolean;
begin
  AValue := 0;
  Result := FCount>0;
  if Result then AValue := FItems[0];
end;

function TMinHeap.TryPop(out AValue: Integer): Boolean;
var I,C,V: Integer;
begin
  Result := TryPeek(AValue);
  if not Result then Exit;
  Dec(FCount);
  if FCount=0 then Exit;
  V := FItems[FCount]; I := 0;
  // I < Count div 2 ensures a child exists and avoids index overflow.
  while I<FCount div 2 do begin
    C := I*2+1;
    if C+1<FCount then
      if FItems[C+1]<FItems[C] then Inc(C);
    if V<=FItems[C] then Break;
    FItems[I] := FItems[C]; I := C;
  end;
  FItems[I] := V;
end;
end.
