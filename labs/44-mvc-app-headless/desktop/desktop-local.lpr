program DesktopLocal;

{$mode delphi}{$H+}

uses
  cthreads, Interfaces, Forms,
  lab.control.contracts, lab.control.application, lab.desktop.form;

var
  Room: ILabControlRoom;
  Window: TControlRoomForm;
begin
  Application.Initialize;
  Room := TLabControlRoomService.Create;
  Application.CreateForm(TControlRoomForm, Window);
  Window.Bind(Room, 'Local core - no HTTP server');
  Room := nil;
  Application.Run;
end.
