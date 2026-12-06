program Lab02RttiJson;

{$mode delphi}{$H+}

uses
  SysUtils,
  mormot.core.base,
  // ObjectToJson() e' dichiarata qui, non in mormot.core.json.
  mormot.core.text,
  // JsonToObject() ed IsValidJson() forniscono il parsing e i controlli.
  mormot.core.json;

type
  // TSynPersistent è una base leggera per DTO con RTTI e JSON, non una tabella ORM.
  TProbeDto = class(TSynPersistent)
  private
    FName: RawUtf8;
    FIntervalSeconds: Integer;
  published
    // mORMot2 legge le proprietà published per serializzare l'oggetto.
    property Name: RawUtf8 read FName write FName;
    property IntervalSeconds: Integer read FIntervalSeconds write FIntervalSeconds;
  end;

var
  Original, Restored: TProbeDto;
  Json: RawUtf8;
  OriginalJson: RawUtf8;
  Valid: Boolean;
begin
  Original := TProbeDto.Create;
  try
    Original.Name := 'linux.heartbeat';
    Original.IntervalSeconds := 30;
    Json := ObjectToJson(Original);

    // IsValidJson con Strict=True rifiuta le estensioni JSON tollerate
    // dal parser di mORMot2, quindi verifichiamo il formato interoperabile.
    if not IsValidJson(Json, True) then
      raise Exception.Create('Generated JSON is not strict JSON');
    // Copy() genera un secondo buffer: assegnare RawUtf8 direttamente
    // condividerebbe la stessa memoria per reference counting.
    OriginalJson := Copy(Json, 1, Length(Json));

    Restored := TProbeDto.Create;
    try
      // JsonToObject lavora in-place e puo' modificare Pointer(Json).
      // ObjectLoadJson crea una copia privata: il payload di origine
      // deve restare immutato dopo la deserializzazione.
      Valid := ObjectLoadJson(Restored, Json);
      if not Valid then
        raise Exception.Create('mORMot2 failed to parse its JSON');
      if (Json <> OriginalJson) or (not IsValidJson(Json, True)) then
        raise Exception.Create('JSON input was modified by parsing');
      if (Restored.Name <> Original.Name) or
         (Restored.IntervalSeconds <> Original.IntervalSeconds) then
        raise Exception.Create('RTTI/JSON round-trip changed the DTO');

      WriteLn('JSON: ', Json);
      WriteLn('PASS Lab 02: TSynPersistent RTTI and JSON round-trip');
    finally
      Restored.Free;
    end;
  finally
    Original.Free;
  end;
end.
