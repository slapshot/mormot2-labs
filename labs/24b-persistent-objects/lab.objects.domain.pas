unit lab.objects.domain;
{$mode delphi}{$H+}
interface
type
  TItemData=record
    ID:Integer;
    Amount:Int64;
    Payload:RawByteString;
  end;
  TItemDataArray=array of TItemData;
  TBusinessItem=class
  private
    FData:TItemData;
    FDirty:Boolean;
  public
    constructor Create(const Data:TItemData);
    function Snapshot:TItemData;
    procedure SetAmount(Value:Int64);
    procedure MarkClean;
    property Dirty:Boolean read FDirty;
  end;
procedure Require(B:Boolean;const Msg:string);
function ExpectedAmount(ID:Integer):Int64;
function ExpectedPayload(ID:Integer):RawByteString;
implementation
uses SysUtils;
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
function ExpectedAmount(ID:Integer):Int64;
begin Result:=ID mod 20001-10000 end;
function ExpectedPayload(ID:Integer):RawByteString;
var S:string;
begin
  S:=IntToStr(ID);
  Result:=RawByteString(StringOfChar('0',64-Length(S))+S);
end;
constructor TBusinessItem.Create(const Data:TItemData);
begin
  inherited Create;
  Require(Data.ID>0,'Invalid ID');
  FData:=Data;
end;
function TBusinessItem.Snapshot:TItemData;
begin Result:=FData end;
procedure TBusinessItem.SetAmount(Value:Int64);
begin
  if FData.Amount<>Value then
  begin FData.Amount:=Value; FDirty:=True end;
end;
procedure TBusinessItem.MarkClean;
begin FDirty:=False end;
end.
