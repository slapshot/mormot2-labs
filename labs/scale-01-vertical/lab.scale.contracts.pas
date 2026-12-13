unit lab.scale.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

const
  SCALE_MAX_LINKS = 1000000;
  SCALE_TARGET_PREFIX: RawUtf8 = 'https://example.invalid/';

type
  TScaleMode = (scMemory, scResident, scSqlite);
  TLinkOutcome = (loFound, loMissing, loUnavailable, loInvalid,
    loReadOnly, loCapacity, loUpdated);
  TLinkValue = record
    Target: RawUtf8;
    Expires: Int64; // UTC Unix seconds; zero means no expiration
    Active: Boolean;
  end;

function ValidCode(const Code: RawUtf8): Boolean;
function ValidLink(const Value: TLinkValue): Boolean;
function FixtureCode(Id: Integer): RawUtf8;
function FixtureValue(Id: Integer): TLinkValue;
function ParseMutation(const Body: RawByteString; out Code: RawUtf8;
  out Value: TLinkValue): Boolean;
function UnixNow: Int64;

implementation

uses
  SysUtils, DateUtils;

function ValidCode(const Code: RawUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Length(Code) = 0) or (Length(Code) > 64) then Exit;
  for I := 1 to Length(Code) do
    if not (Code[I] in ['a'..'z', '0'..'9', '-', '_']) then Exit;
  Result := True;
end;

function ValidLink(const Value: TLinkValue): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Value.Expires < 0) or (Length(Value.Target) > 512) or
     (Length(Value.Target) <= Length(SCALE_TARGET_PREFIX)) or
     (Copy(Value.Target, 1, Length(SCALE_TARGET_PREFIX)) <> SCALE_TARGET_PREFIX) then Exit;
  // Synthetic destinations only. No CRLF, percent escapes, query or fragment.
  for I := Length(SCALE_TARGET_PREFIX) + 1 to Length(Value.Target) do
    if not (Value.Target[I] in ['a'..'z', 'A'..'Z', '0'..'9', '/', '-', '_', '.']) then Exit;
  Result := True;
end;

function FixtureCode(Id: Integer): RawUtf8;
begin
  Result := 'l' + RawUtf8(IntToStr(Id));
end;

function FixtureValue(Id: Integer): TLinkValue;
begin
  Result.Target := SCALE_TARGET_PREFIX + 'v1/' + RawUtf8(IntToStr(Id));
  Result.Expires := 0;
  Result.Active := True;
end;

function ParseMutation(const Body: RawByteString; out Code: RawUtf8;
  out Value: TLinkValue): Boolean;
var
  Rest, Expiry, State: RawByteString;
  I, P: Integer;
  function TakeField(out Field: RawByteString): Boolean;
  var
    At: Integer;
  begin
    At := Pos(#9, Rest);
    Result := At > 0;
    if Result then
    begin
      Field := Copy(Rest, 1, At - 1);
      Delete(Rest, 1, At);
    end;
  end;
var
  Key, Target: RawByteString;
begin
  Result := False;
  Code := '';
  Value := Default(TLinkValue);
  if (Length(Body) = 0) or (Length(Body) > 1024) then Exit;
  Rest := Body;
  if not TakeField(Key) then Exit;
  if not TakeField(Target) then Exit;
  if not TakeField(Expiry) then Exit;
  State := Rest;
  if (State <> '0') and (State <> '1') then Exit;
  P := Length(Expiry);
  if (P < 1) or (P > 19) then Exit;
  for I := 1 to P do
    if not (Expiry[I] in ['0'..'9']) then Exit;
  if not TryStrToInt64(string(Expiry), Value.Expires) then Exit;
  Code := RawUtf8(Key);
  Value.Target := RawUtf8(Target);
  Value.Active := State = '1';
  Result := ValidCode(Code) and ValidLink(Value);
end;

function UnixNow: Int64;
begin
  Result := DateTimeToUnix(Now, False);
end;

end.
