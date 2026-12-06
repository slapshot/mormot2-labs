program Lab02RttiJson;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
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

type
  TLabCase = class(TSynTestCase)
  published
    procedure RoundTrip;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TLabCase.RoundTrip;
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
    Check(IsValidJson(Json, True), 'Strict JSON');
    // Copy() genera un secondo buffer: assegnare RawUtf8 direttamente
    // condividerebbe la stessa memoria per reference counting.
    OriginalJson := Copy(Json, 1, Length(Json));

    Restored := TProbeDto.Create;
    try
      // JsonToObject lavora in-place e puo' modificare Pointer(Json).
      // ObjectLoadJson crea una copia privata: il payload di origine
      // deve restare immutato dopo la deserializzazione.
      Valid := ObjectLoadJson(Restored, Json);
      Check(Valid, 'JSON parsed');
      Check(Json = OriginalJson, 'Input unchanged');
      Check(IsValidJson(Json, True), 'Input remains strict JSON');
      Check(Restored.Name = Original.Name, 'Name preserved');
      Check(Restored.IntervalSeconds = Original.IntervalSeconds, 'Interval preserved');

      WriteLn('JSON: ', Json);

    finally
      Restored.Free;
    end;
  finally
    Original.Free;
  end;
end;

procedure TLabSuite.Behaviors;
begin
  AddCase(TLabCase);
end;

begin
  TLabSuite.RunAsConsole('Lab 02 - native regression');
end.
