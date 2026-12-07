unit lab.control.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // DTO di sola lettura, indipendente da REST/ORM/template.
  TLabAssetView = record
    PublicId: RawUtf8;
    DisplayName: RawUtf8;
    Liveness: RawUtf8;
    FunctionalHealth: RawUtf8;
  end;

  TLabDashboardView = record
    Router: TLabAssetView;
    Api: TLabAssetView;
    Revision: Integer;
  end;

  // Application event port: no GUI, network or ORM types.
  TControlRoomChanged = record
    Revision: Integer;
  end;

  IControlRoomEvents = interface
    ['{30927C8C-5DE6-46F7-92D3-70AA15E3ACDD}']
    procedure Changed(const Event: TControlRoomChanged);
  end;

  // Uno stesso servizio e' visto dal controller MVC e dall'endpoint action
  // solo attraverso il contratto. Non esponiamo oggetti o entita' ORM.
  ILabControlRoom = interface
    ['{8CBE8124-6844-486C-9C17-63B455816197}']
    function Read(out Snapshot: TLabDashboardView): Boolean;
    function SetFunctionalHealth(const PublicId, NewHealth: RawUtf8): Boolean;
  end;

implementation

end.
