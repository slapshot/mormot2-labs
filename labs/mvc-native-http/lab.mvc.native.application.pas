unit lab.mvc.native.application;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  Variants,
  mormot.core.base,
  mormot.core.text, // TUriMethod/mGET dichiarati qui nel pin 6dbdf7453
  mormot.core.mvc,
  mormot.rest.mvc,
  mormot.rest.core,
  lab.mvc.native.contracts;

type
  // L'interfaccia IInvokable eredita Default/Error di IMvcApplication.
  // Il runner mORMot pubblica i metodi via RTTI, non tramite il nostro routing.
  ILabMvcApplication = interface(IMvcApplication)
    ['{F473C55F-DC05-42BD-9A60-30F819FB3ACA}']
  end;

  // Solo questo adapter conosce MVC. Non conosce TOrm o SQLite.
  TLabMvcApplication = class(TMvcApplicationRest, ILabMvcApplication)
  private
    FOverview: ILabOverviewReader;
  public
    constructor Create(const Overview: ILabOverviewReader); reintroduce;
    procedure Start(ARest: TRest; const TemplatesFolder: TFileName); reintroduce;
    procedure Default(var Scope: variant);
  end;

implementation

uses
  mormot.core.variants;

constructor TLabMvcApplication.Create(const Overview: ILabOverviewReader);
begin
  inherited Create;
  if Overview = nil then
    raise Exception.Create('OverviewReader required');
  FOverview := Overview;
end;

procedure TLabMvcApplication.Start(ARest: TRest;
  const TemplatesFolder: TFileName);
begin
  inherited Start(ARest, TypeInfo(ILabMvcApplication));
  // Proprietario: TMvcApplication.Free distrugge fMainRunner e sessione.
  // bypassAuthentication vale SOLTANTO per questo test localhost:
  // non spostare la configurazione nel server produttivo.
  fMainRunner := TMvcRunOnRestServer.Create(
    Self, TemplatesFolder, nil, 'ui', nil,
    [allowJsonFormat, bypassAuthentication], [mGET]);
end;

procedure TLabMvcApplication.Default(var Scope: variant);
var
  Overview: TLabOverview;
begin
  if not FOverview.Read(Overview) then
  begin
    RedirectError(404);
    Exit;
  end;
  // Le View e /json ricevono la stessa proiezione, senza classi ORM.
  Scope := _ObjFast(['Caption', Overview.Caption,
                     'HealthText', Overview.HealthText]);
end;

end.
