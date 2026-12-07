unit lab.desktop.http;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base, lab.control.contracts;

type
  // Remote proxy implements the same caller contract, but imports no BOM
  // or application implementation. Fixed loopback, synthetic lab only.
  TRemoteControlRoom = class(TInterfacedObject, ILabControlRoom)
  private
    FPort: RawUtf8;
  public
    constructor Create(Port: Integer);
    function Read(out Snapshot: TLabDashboardView): Boolean;
    function SetFunctionalHealth(const PublicId, NewHealth: RawUtf8): Boolean;
  end;

implementation

uses
  SysUtils, fpjson, jsonparser,
  mormot.net.sock, mormot.net.client;

constructor TRemoteControlRoom.Create(Port: Integer);
begin
  inherited Create;
  if (Port < 1024) or (Port > 65535) then
    raise Exception.Create('Invalid loopback port');
  FPort := RawUtf8(IntToStr(Port));
end;

function RequiredString(Obj: TJSONObject; const Key: string): RawUtf8;
var V: TJSONData;
begin
  V := Obj.Find(Key);
  if (V = nil) or (V.JSONType <> jtString) then
    raise Exception.Create('Invalid snapshot field: ' + Key);
  Result := RawUtf8(V.AsString);
end;

procedure ReadAsset(Obj: TJSONObject; const Prefix: string;
  out Asset: TLabAssetView);
begin
  Asset.PublicId := RequiredString(Obj, Prefix + 'Id');
  Asset.DisplayName := RequiredString(Obj, Prefix + 'Name');
  Asset.Liveness := RequiredString(Obj, Prefix + 'Liveness');
  Asset.FunctionalHealth := RequiredString(Obj, Prefix + 'Health');
end;

function TRemoteControlRoom.Read(out Snapshot: TLabDashboardView): Boolean;
var
  Client: THttpClientSocket;
  Root, Data, V: TJSONData;
  Obj: TJSONObject;
  Temp: TLabDashboardView;
  Rev: Int64;
begin
  Result := False;
  Client := THttpClientSocket.Open('127.0.0.1', FPort, nlTcp, 1500);
  try
    if Client.Get('/labroom/ui/default/json', 0,
      'Accept: application/json') <> 200 then Exit;
    Root := GetJSON(string(Client.Content));
    try
      if not (Root is TJSONObject) then Exit;
      Data := TJSONObject(Root).Find('Scope');
      if Data = nil then Data := TJSONObject(Root).Find('scope');
      if Data = nil then Data := Root;
      if not (Data is TJSONObject) then Exit;
      Obj := TJSONObject(Data);
      ReadAsset(Obj, 'Router', Temp.Router);
      ReadAsset(Obj, 'Api', Temp.Api);
      V := Obj.Find('Revision');
      if (V = nil) or (V.JSONType <> jtNumber) then Exit;
      if not TryStrToInt64(V.AsJSON, Rev) then Exit;
      if (Rev < 1) or (Rev > High(Integer)) then Exit;
      Temp.Revision := Integer(Rev);
      Snapshot := Temp;
      Result := True;
    finally
      Root.Free;
    end;
  finally
    Client.Free;
  end;
end;

// Encode arbitrary form input as bytes; the server remains the authority
// for domain validation (including unknown asset and invalid health).
function FormEncode(const S: RawUtf8): RawUtf8;
const Hex: array[0..15] of AnsiChar = '0123456789ABCDEF';
var I: Integer; B: Byte;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    B := Ord(S[I]);
    Result := Result + '%' + Hex[B shr 4] + Hex[B and 15];
  end;
end;

function TRemoteControlRoom.SetFunctionalHealth(const PublicId,
  NewHealth: RawUtf8): Boolean;
var
  Client: THttpClientSocket;
  Status: Integer;
begin
  Client := THttpClientSocket.Open('127.0.0.1', FPort, nlTcp, 1500);
  try
    Status := Client.Post('/labroom/change',
      'asset=' + FormEncode(PublicId) + '&health=' + FormEncode(NewHealth),
      'application/x-www-form-urlencoded; charset=utf-8');
    if Status = 400 then Exit(False);
    if Status <> 200 then
      raise Exception.CreateFmt('Unconfirmed HTTP outcome: %d', [Status]);
    Result := True;
  finally
    Client.Free;
  end;
end;

end.
