unit lab.mvc.viewmodel;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.mvc.contracts;

type
  // Controller/ViewModel: costruisce un contesto, NON esegue rendering HTML.
  TLabAssetPageController = class
  private
    FReader: ILabOverviewReader;
  public
    constructor Create(const Reader: ILabOverviewReader);
    function BuildContext(const PublicId: RawUtf8;
      out Context: Variant): Boolean;
  end;

implementation

uses
  SysUtils,
  mormot.core.variants;

constructor TLabAssetPageController.Create(const Reader: ILabOverviewReader);
begin
  inherited Create;
  if Reader = nil then
    raise Exception.Create('Overview reader is required');
  FReader := Reader; // Refcounted: non usare Free sul Reader.
end;

function TLabAssetPageController.BuildContext(const PublicId: RawUtf8;
  out Context: Variant): Boolean;
var
  Data: TLabOverview;
begin
  // Context non contiene ORM, SQL, segreti o un oggetto database.
  Result := FReader.TryGet(PublicId, Data);
  if not Result then
    Exit;
  TDocVariant.New(Context);
  Context.Caption := Data.Caption;
  Context.HealthText := Data.HealthText;
end;

end.
