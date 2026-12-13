unit lab.scale.http;

{$mode delphi}{$H+}

interface

uses
  mormot.net.http, lab.scale.catalog;

type
  // Transport adapter, borrowed catalog. Owner joins listeners before Free.
  TScaleHttp = class
  private
    FCatalog: TScaleCatalog;
  public
    constructor Create(Catalog: TScaleCatalog);
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

implementation

uses
  SysUtils, mormot.core.base, lab.scale.contracts;

constructor TScaleHttp.Create(Catalog: TScaleCatalog);
begin
  inherited Create;
  if Catalog = nil then raise Exception.Create('Catalog required');
  FCatalog := Catalog;
end;

function TScaleHttp.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
var
  Code, Target: RawUtf8;
  V: TLinkValue;
  Outcome: TLinkOutcome;
begin
  Ctxt.OutContentType := 'text/plain; charset=utf-8';
  Ctxt.OutCustomHeaders := 'Cache-Control: no-store';
  Ctxt.OutContent := '';
  if Ctxt.Url = '/links' then
  begin
    if Ctxt.Method <> 'POST' then
    begin
      Ctxt.OutCustomHeaders := Ctxt.OutCustomHeaders + #13#10'Allow: POST';
      Exit(405);
    end;
    if not ParseMutation(Ctxt.InContent, Code, V) then Exit(400);
    Outcome := FCatalog.Mutate(Code, V);
    case Outcome of
      loUpdated: Exit(204);
      loInvalid: Exit(400);
      loReadOnly: Exit(409);
      else Exit(503);
    end;
  end;
  if Ctxt.Method <> 'GET' then
  begin
    Ctxt.OutCustomHeaders := Ctxt.OutCustomHeaders + #13#10'Allow: GET';
    Exit(405);
  end;
  if Ctxt.Url = '/health' then
  begin
    Ctxt.OutContent := 'alive';
    Exit(200);
  end;
  if Ctxt.Url = '/ready' then
  begin
    if not FCatalog.Ready then Exit(503);
    Ctxt.OutContent := 'ready';
    Exit(200);
  end;
  if Ctxt.Url = '/plain' then
  begin
    Ctxt.OutContent := 'scale-01';
    Exit(200);
  end;
  if Ctxt.Url = '/metrics' then
  begin
    Ctxt.OutContent := FCatalog.Metrics;
    Exit(200);
  end;
  if Copy(Ctxt.Url, 1, 3) <> '/r/' then Exit(404);
  Code := Copy(Ctxt.Url, 4, MaxInt);
  Outcome := FCatalog.Resolve(Code, UnixNow, Target);
  case Outcome of
    loFound:
      begin
        Ctxt.OutCustomHeaders := Ctxt.OutCustomHeaders + #13#10'Location: ' + Target;
        Result := 302;
      end;
    loInvalid: Result := 400;
    loMissing: Result := 404;
    else Result := 503;
  end;
end;

end.
