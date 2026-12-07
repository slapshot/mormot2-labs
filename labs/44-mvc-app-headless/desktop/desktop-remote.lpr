program DesktopRemote;

{$mode delphi}{$H+}

uses
  cthreads, Interfaces, Forms, SysUtils,
  lab.control.contracts, lab.desktop.http, lab.desktop.form, lab.desktop.push;

var
  Room: ILabControlRoom;
  Window: TControlRoomForm;
  Port: Integer;
  Push: TDesktopPush;
begin
  Port := 8098;
  if (ParamCount > 1) or
    ((ParamCount = 1) and not TryStrToInt(ParamStr(1), Port)) then
  begin
    WriteLn('Usage: desktop-remote [loopback port]');
    Halt(2);
  end;
  if (Port < 1024) or (Port > 65535) then Halt(2);
  Room := TRemoteControlRoom.Create(Port);
  Application.Initialize;
  Application.CreateForm(TControlRoomForm, Window);
  Window.Bind(Room, 'Remote core - 127.0.0.1:' + IntToStr(Port));
  Room := nil;
  Push := TDesktopPush.Create(Port, Window.RefreshFromEvent, Window.PushDisconnected);
  Window.OwnNotifications(Push);
  Push.Start;
  Application.Run;
end.
