unit lab.api.fake;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.api.contracts;

type
  // Fake immutabile di laboratorio: nessuna connessione DB.
  // Ownership tramite interfaccia reference-counted.
  TLab13FakeReader = class(TInterfacedObject, ILab13AssetHealthReader)
  public
    function TryGet(const PublicId: RawUtf8;
      out Health: TLab13AssetHealth): Boolean;
  end;

implementation

function TLab13FakeReader.TryGet(const PublicId: RawUtf8;
  out Health: TLab13AssetHealth): Boolean;
begin
  Health := Default(TLab13AssetHealth);
  Result := True;
  Health.PublicId := PublicId;
  Health.LastObservedAtMs := 1763913600000; // timestamp fittizio, deterministico
  if PublicId = 'edge-01' then
  begin
    Health.Liveness := llAlive;
    Health.FunctionalHealth := lhHealthy;
    Health.AdminMode := laEnabled;
  end
  else if PublicId = 'edge-02' then
  begin
    Health.Liveness := llLate;
    Health.FunctionalHealth := lhDegraded;
    Health.AdminMode := laMaintenance;
  end
  else
    Result := False;
end;

end.
