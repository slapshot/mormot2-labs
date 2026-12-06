unit lab.api.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // L'API pubblica usa DTO propri: il tipo TOrm non esce dal backend.
  TLab13Liveness = (llUnknown, llAlive, llLate, llOffline);
  TLab13FunctionalHealth = (lhUnknown, lhHealthy, lhDegraded, lhFailed);
  TLab13AdminMode = (laEnabled, laMaintenance, laPaused);

  TLab13AssetHealth = record
    PublicId: RawUtf8;
    Liveness: TLab13Liveness;
    FunctionalHealth: TLab13FunctionalHealth;
    AdminMode: TLab13AdminMode;
    LastObservedAtMs: Int64;
  end;

  // Lettura senza TOrm né SQL. Fakes e futuri adapter condividono questo
  // contratto, ma auth, scope e paginazione REST NON sono parte del lab.
  ILab13AssetHealthReader = interface
    ['{0D792A30-5422-4D6A-96B7-615C3AE3E301}']
    function TryGet(const PublicId: RawUtf8;
      out Health: TLab13AssetHealth): Boolean;
  end;

implementation

end.
