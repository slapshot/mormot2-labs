unit lab.control.domain;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // Asset didattico derivato SOLO dal vocabolario del BOM proposto.
  // NON e' TOrmAsset, non rappresenta uno stato persistito/validato.
  TLabAssetState = record
    PublicId: RawUtf8;
    DisplayName: RawUtf8;
    Liveness: RawUtf8;
    FunctionalHealth: RawUtf8;
  end;

function IsValidFunctionalHealth(const Value: RawUtf8): Boolean;

implementation

function IsValidFunctionalHealth(const Value: RawUtf8): Boolean;
begin
  // Le transizioni operative non cambiano automaticamente la liveness.
  Result := (Value = 'Healthy') or (Value = 'Unhealthy');
end;

end.
