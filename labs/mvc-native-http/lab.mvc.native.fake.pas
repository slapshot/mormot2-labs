unit lab.mvc.native.fake;

{$mode delphi}{$H+}

interface

uses
  lab.mvc.native.contracts;

type
  // L'implementazione puo' essere sostituita senza cambiare il controller.
  TLabFakeOverviewReader = class(TInterfacedObject, ILabOverviewReader)
  public
    function Read(out Overview: TLabOverview): Boolean;
  end;

implementation

function TLabFakeOverviewReader.Read(out Overview: TLabOverview): Boolean;
begin
  // Il markup ostile verifica l'escaping di Mustache su una vera rotta MVC.
  Overview.Caption := '<script>alert(1)</script>';
  Overview.HealthText := 'alive';
  Result := True;
end;

end.
