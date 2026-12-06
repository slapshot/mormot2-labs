unit lab.read.contracts;
{$mode delphi}{$H+}
interface
type
  TQueryKind = (qPoint, qRange, qProjection, qGroup, qOffset, qKeyset);
  TReadMode = (rmRaw, rmTable, rmObject);
  TReadResult = record
    Rows: Integer;
    Digest: Int64;
    procedure AddInt(V: Int64);
    procedure AddText(const V: RawByteString);
  end;
const
  QueryNames: array[TQueryKind] of string = ('point','range','projection','group','offset','keyset');
  ModeNames: array[TReadMode] of string = ('raw','table','object');
function WhereFor(Q: TQueryKind; N: Integer): UTF8String;
function FieldsFor(Q: TQueryKind): UTF8String;
function SqlFor(Q: TQueryKind; N: Integer): UTF8String;
function Supports(Q: TQueryKind; M: TReadMode): Boolean;
implementation
uses SysUtils;
procedure TReadResult.AddInt(V: Int64);
begin
  // Modulo positivo e intermedi entro Int64: identico all'oracolo Python.
  Digest := (Digest * 131 + (V mod 1000000007) + 1000000007) mod 1000000007;
end;
procedure TReadResult.AddText(const V: RawByteString);
var I: Integer;
begin
  AddInt(Length(V));
  for I := 1 to Length(V) do AddInt(Ord(V[I]));
end;
function WhereFor(Q: TQueryKind; N: Integer): UTF8String;
begin
  case Q of
    qPoint: Result := 'ID=' + IntToStr(N div 2);
    qRange,qProjection: Result := 'Sensor=17 AND SeqNo BETWEEN '+IntToStr(N div 4)+' AND '+IntToStr(N*3 div 4)+' ORDER BY SeqNo';
    qGroup: Result := 'GROUP BY Sensor ORDER BY Sensor';
    qOffset: Result := 'ORDER BY SeqNo LIMIT 64 OFFSET '+IntToStr(N div 2);
    qKeyset: Result := 'SeqNo>'+IntToStr(N div 2)+' ORDER BY SeqNo LIMIT 64';
  end;
end;
function FieldsFor(Q: TQueryKind): UTF8String;
begin
  case Q of
    qProjection: Result := 'ID,Amount';
    qGroup: Result := 'Sensor,count(*) AS N,sum(Amount) AS Total';
  else Result := 'ID,SeqNo,Sensor,Amount,LabelText';
  end;
end;
function SqlFor(Q: TQueryKind; N: Integer): UTF8String;
begin
  Result := 'SELECT '+FieldsFor(Q)+' FROM Lab23ReadRow ';
  if not (Q in [qGroup,qOffset]) then Result := Result+'WHERE ';
  Result := Result+WhereFor(Q,N);
end;
function Supports(Q: TQueryKind; M: TReadMode): Boolean;
begin
  Result := (M<>rmObject) or not (Q in [qGroup,qProjection,qOffset,qKeyset]);
end;
end.
