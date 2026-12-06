unit lab.control.mvc;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  Variants,
  mormot.core.base,
  mormot.core.text,
  mormot.core.mvc,
  mormot.rest.mvc,
  mormot.rest.core,
  lab.control.contracts;

type
  ILabControlMvcApplication = interface(IMvcApplication)
    ['{6113BEF1-E69E-479D-B709-1FE07C4B637A}']
  end;

  // MVC = presenter/adapter. Nessun import ORM o classe del dominio.
  TLabControlMvcApplication = class(TMvcApplicationRest, ILabControlMvcApplication)
  private
    FRoom: ILabControlRoom;
  public
    constructor Create(const Room: ILabControlRoom); reintroduce;
    procedure Start(ARest: TRest; const ViewsFolder, PublicFolder: TFileName); reintroduce;
    procedure Default(var Scope: variant);
  end;

implementation

uses
  mormot.core.variants;

constructor TLabControlMvcApplication.Create(const Room: ILabControlRoom);
begin
  inherited Create;
  if Room = nil then
    raise Exception.Create('ILabControlRoom is required');
  FRoom := Room;
end;

procedure TLabControlMvcApplication.Start(ARest: TRest;
  const ViewsFolder, PublicFolder: TFileName);
var
  Runner: TMvcRunOnRestServer;
begin
  inherited Start(ARest, TypeInfo(ILabControlMvcApplication));
  // publishStatic permette al MVC di servire JS/CSS senza un secondo server.
  // bypassAuthentication SOLO nel laboratorio vincolato a 127.0.0.1.
  Runner := TMvcRunOnRestServer.Create(
    Self, ViewsFolder, nil, 'ui', nil,
    [allowJsonFormat, bypassAuthentication, publishStatic], [mGET]);
  Runner.Views.ViewStaticFolder := IncludeTrailingPathDelimiter(PublicFolder);
  fMainRunner := Runner; // owned e distrutto da TMvcApplication.
end;

procedure TLabControlMvcApplication.Default(var Scope: variant);
var
  Data: TLabDashboardView;
begin
  if not FRoom.Read(Data) then
  begin
    RedirectError(404);
    Exit;
  end;
  // Il DTO JSON della rotta /json e' la stessa proiezione della pagina.
  // Non usa published ORM, SQL o stato macchina reale.
  Scope := _ObjFast([
    'RouterId', Data.Router.PublicId,
    'RouterName', Data.Router.DisplayName,
    'RouterLiveness', Data.Router.Liveness,
    'RouterHealth', Data.Router.FunctionalHealth,
    'ApiId', Data.Api.PublicId,
    'ApiName', Data.Api.DisplayName,
    'ApiLiveness', Data.Api.Liveness,
    'ApiHealth', Data.Api.FunctionalHealth,
    'Revision', Data.Revision
  ]);
end;

end.
