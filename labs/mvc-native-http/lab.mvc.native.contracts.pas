unit lab.mvc.native.contracts;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base;

type
  // Read-model independente da SQL, ORM, HTTP e template.
  TLabOverview = record
    Caption: RawUtf8;
    HealthText: RawUtf8;
  end;

  // Solo il controller MVC usera' questa porta applicativa.
  ILabOverviewReader = interface
    ['{FE998413-F378-4960-9C75-1E1396E913C2}']
    function Read(out Overview: TLabOverview): Boolean;
  end;

implementation

end.
