unit lab.tpl.mustache;

{$mode delphi}{$H+}

interface

uses
  SysUtils, // TFileName e dichiarato in SysUtils e serve nell'interface
  mormot.core.base,
  lab.tpl.contracts;

type
  TLabSynMustacheRenderer = class(TInterfacedObject, ILabTemplateRenderer)
  private
    FEmail: RawUtf8;
    FNotification: RawUtf8;
    FMonitoring: RawUtf8;
    FSignature: RawUtf8;
    function ContextFrom(const Data: TLabMessageData): Variant;
  public
    constructor Create(const TemplatesFolder: TFileName);
    function RenderEmailHtml(const Data: TLabMessageData): RawUtf8;
    function RenderNotificationHtml(const Data: TLabMessageData): RawUtf8;
    function RenderMonitoringHtml(const Data: TLabMessageData): RawUtf8;
  end;

implementation

uses
  mormot.core.os,
  mormot.core.variants,
  mormot.core.mustache;

function LoadTemplate(const Folder, Filename: TFileName): RawUtf8;
var
  FullPath: TFileName;
begin
  FullPath := IncludeTrailingPathDelimiter(Folder) + Filename;
  if not FileExists(FullPath) then
    raise Exception.Create('Template missing: ' + Filename);
  Result := RawUtf8(StringFromFile(FullPath));
  if Result = '' then
    raise Exception.Create('Empty/unreadable template: ' + Filename);
end;

constructor TLabSynMustacheRenderer.Create(const TemplatesFolder: TFileName);
begin
  inherited Create;
  if not DirectoryExists(TemplatesFolder) then
    raise Exception.Create('Template folder missing: ' + TemplatesFolder);
  // Nessun accesso ai file nel percorso di rendering.
  FEmail := LoadTemplate(TemplatesFolder, 'email.html');
  FNotification := LoadTemplate(TemplatesFolder, 'notification.html');
  FMonitoring := LoadTemplate(TemplatesFolder, 'monitoring.html');
  FSignature := LoadTemplate(TemplatesFolder, 'signature.html');
  // Parse crea o riusa una cache interna: non liberare le istanze ritornate.
  TSynMustache.Parse(FEmail);
  TSynMustache.Parse(FNotification);
  TSynMustache.Parse(FMonitoring);
  TSynMustache.Parse(FSignature);
end;

function TLabSynMustacheRenderer.ContextFrom(
  const Data: TLabMessageData): Variant;
begin
  TDocVariant.New(Result);
  Result.AssetId := Data.AssetId;
  Result.Title := Data.Title;
  Result.Detail := Data.Detail;
  Result.State := Data.State;
  Result.IncidentCount := Data.IncidentCount;
  Result.HasIncidents := Data.IncidentCount > 0;
end;

function TLabSynMustacheRenderer.RenderEmailHtml(
  const Data: TLabMessageData): RawUtf8;
var
  Context: Variant;
begin
  Context := ContextFrom(Data);
  // CreateOwned viene liberato da TSynMustache.Render nel suo finally.
  Result := TSynMustache.Parse(FEmail).Render(
    Context, TSynMustachePartials.CreateOwned(['signature', FSignature]));
end;

function TLabSynMustacheRenderer.RenderNotificationHtml(
  const Data: TLabMessageData): RawUtf8;
begin
  Result := TSynMustache.Parse(FNotification).Render(ContextFrom(Data));
end;

function TLabSynMustacheRenderer.RenderMonitoringHtml(
  const Data: TLabMessageData): RawUtf8;
begin
  Result := TSynMustache.Parse(FMonitoring).Render(ContextFrom(Data));
end;

end.
