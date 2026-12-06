unit lab.mvc.view;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

function RenderAssetOverview(const Context: Variant): RawUtf8;

implementation

uses
  mormot.core.mustache;

const
  // Le doppie graffe fanno escaping HTML. Evitiamo {{{ }}} su input esterno.
  OVERVIEW_TEMPLATE: RawUtf8 =
    '<article><h1>{{Caption}}</h1><p>{{HealthText}}</p></article>';

function RenderAssetOverview(const Context: Variant): RawUtf8;
begin
  // Parse mantiene una cache thread-safe gestita da mORMot2:
  // NON liberare con Free l'istanza restituita dalla classe.
  Result := TSynMustache.Parse(OVERVIEW_TEMPLATE).Render(Context);
end;

end.
