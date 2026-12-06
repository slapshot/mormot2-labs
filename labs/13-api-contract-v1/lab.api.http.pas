unit lab.api.http;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  mormot.net.http,
  lab.api.contracts;

type
  // HTTP adapter: non conosce i dati persistiti e non crea TOrm.
  // Read-only: non registra alcun comando mutativo.
  TLab13HttpController = class
  private
    FReader: ILab13AssetHealthReader;
    class function ValidPublicId(const Id: RawUtf8): Boolean; static;
  public
    constructor Create(const Reader: ILab13AssetHealthReader);
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

implementation

uses
  SysUtils,
  lab.api.presenter;

const
  ASSET_PREFIX: RawUtf8 = '/api/v1/assets/';
  HEALTH_SUFFIX: RawUtf8 = '/health';

constructor TLab13HttpController.Create(
  const Reader: ILab13AssetHealthReader);
begin
  inherited Create;
  if Reader = nil then
    raise Exception.Create('Missing ILab13AssetHealthReader');
  FReader := Reader;
end;

class function TLab13HttpController.ValidPublicId(
  const Id: RawUtf8): Boolean;
var
  I: PtrInt;
  C: AnsiChar;
begin
  Result := False;
  // Un UUID canonico verra' gestito in produzione. Per questo lab
  // permettiamo solo ASCII non ambiguo, max 64 char, no slash/percent.
  if (Length(Id) < 1) or (Length(Id) > 64) then
    Exit;
  for I := 1 to Length(Id) do
  begin
    C := Id[I];
    if not ((C >= 'a') and (C <= 'z')) and
       not ((C >= '0') and (C <= '9')) and
       (C <> '-') and (C <> '_') then
      Exit;
  end;
  Result := True;
end;

function TLab13HttpController.Handle(
  Ctxt: THttpServerRequestAbstract): Cardinal;
var
  PublicId: RawUtf8;
  Row: TLab13AssetHealth;
  Url: RawUtf8;
  PrefixLen, SuffixLen: PtrInt;
begin
  Ctxt.OutContentType := 'application/json; charset=utf-8';
  Ctxt.OutCustomHeaders := 'Cache-Control: no-store';
  Url := Ctxt.Url;
  if Url = '/api/v1/health' then
  begin
    if Ctxt.Method <> 'GET' then
    begin
      Ctxt.OutCustomHeaders := 'Cache-Control: no-store'#13#10'Allow: GET';
      Ctxt.OutContent := TLab13JsonPresenter.Error(
        'method_not_allowed', 'Only GET is allowed');
      Exit(405);
    end;
    Ctxt.OutContent := TLab13JsonPresenter.ServiceHealth;
    Exit(200);
  end;

  PrefixLen := Length(ASSET_PREFIX);
  SuffixLen := Length(HEALTH_SUFFIX);
  // Il routing e' esatto: /api/v1/assets/{id}/health, senza trailing
  // segments né query portate erroneamente nel path del contratto.
  if (Length(Url) < PrefixLen + SuffixLen) or
     (Copy(Url, 1, PrefixLen) <> ASSET_PREFIX) or
     (Copy(Url, Length(Url) - SuffixLen + 1, SuffixLen) <> HEALTH_SUFFIX) then
  begin
    Ctxt.OutContent := TLab13JsonPresenter.Error(
      'not_found', 'Endpoint not found');
    Exit(404);
  end;

  PublicId := Copy(Url, PrefixLen + 1,
    Length(Url) - PrefixLen - SuffixLen);
  if not ValidPublicId(PublicId) then
  begin
    Ctxt.OutContent := TLab13JsonPresenter.Error(
      'invalid_asset_id', 'Asset id is invalid');
    Exit(400);
  end;
  if Ctxt.Method <> 'GET' then
  begin
    Ctxt.OutCustomHeaders := 'Cache-Control: no-store'#13#10'Allow: GET';
    Ctxt.OutContent := TLab13JsonPresenter.Error(
      'method_not_allowed', 'Only GET is allowed');
    Exit(405);
  end;
  if not FReader.TryGet(PublicId, Row) then
  begin
    Ctxt.OutContent := TLab13JsonPresenter.Error(
      'asset_not_found', 'Asset does not exist');
    Exit(404);
  end;
  Ctxt.OutContent := TLab13JsonPresenter.Asset(Row);
  Result := 200;
end;

end.
