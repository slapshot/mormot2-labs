unit lab.control.actions;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  mormot.core.base,
  mormot.rest.server,
  lab.control.contracts;

type
  // Un singolo endpoint POST esplicito; separato dal controller GET-only MVC.
  TLabControlActions = class
  private
    FRoom: ILabControlRoom;
  public
    constructor Create(const Room: ILabControlRoom);
    procedure Change(Ctxt: TRestServerUriContext);
  end;

implementation

constructor TLabControlActions.Create(const Room: ILabControlRoom);
begin
  inherited Create;
  if Room = nil then
    raise Exception.Create('ILabControlRoom is required');
  FRoom := Room;
end;

procedure TLabControlActions.Change(Ctxt: TRestServerUriContext);
var
  Asset, Health: RawUtf8;
begin
  // Input dal form POST; qualunque ID/stato ignoto e' rifiutato.
  Asset := Ctxt.InputUtf8OrVoid['asset'];
  Health := Ctxt.InputUtf8OrVoid['health'];
  if not FRoom.SetFunctionalHealth(Asset, Health) then
  begin
    Ctxt.Error('invalid asset or state', 400);
    Exit;
  end;
  // Overload JSON del framework: header Content-Type e booleano gestiti da mORMot.
  Ctxt.Returns(['updated', True], 200);
end;

end.
