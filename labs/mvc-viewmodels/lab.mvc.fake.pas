unit lab.mvc.fake;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.mvc.contracts;

type
  // Adapter volutamente indipendente da REST e SQLite per testare il controller.
  TLabFakeOverviewReader = class(TInterfacedObject, ILabOverviewReader)
  private
    FId: RawUtf8;
    FOverview: TLabOverview;
  public
    constructor Create(const Id: RawUtf8; const Overview: TLabOverview);
    function TryGet(const PublicId: RawUtf8;
      out Overview: TLabOverview): Boolean;
  end;

implementation

constructor TLabFakeOverviewReader.Create(const Id: RawUtf8;
  const Overview: TLabOverview);
begin
  inherited Create;
  FId := Id;
  FOverview := Overview;
end;

function TLabFakeOverviewReader.TryGet(const PublicId: RawUtf8;
  out Overview: TLabOverview): Boolean;
begin
  Overview.Caption := '';
  Overview.HealthText := '';
  Result := PublicId = FId;
  if Result then
    Overview := FOverview;
end;

end.
