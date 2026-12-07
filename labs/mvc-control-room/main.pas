program LabMvcControlRoom;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base,
  mormot.core.text,
  mormot.orm.core,
  mormot.rest.server,
  mormot.rest.memserver,
  mormot.rest.http.server,
  mormot.net.ws.async,
  lab.control.push,
  lab.control.contracts,
  lab.control.application,
  lab.control.mvc,
  lab.control.actions;

type
  // Il framework MVC richiede qui un TRestServer con TOrmModel.
  // Questa tabella fittizia non e' esposta e non e' un BOM di produzione.
  TOrmLabPlaceholder = class(TOrm)
  private
    FLabel: RawUtf8;
  published
    property LabelText: RawUtf8 read FLabel write FLabel;
  end;

type
  TControlTests=class(TSynTestCase)
  published
    procedure StateAndRevision;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure ControlRoom;
  end;
procedure TControlTests.StateAndRevision;
var S:ILabControlRoom; D:TLabDashboardView;
begin
  S:=TLabControlRoomService.Create;
  Check(S.Read(D),'Initial snapshot');
  Check(D.Revision=1,'Initial revision');
  Check(S.SetFunctionalHealth('demo-router','Unhealthy'),'Accepted change');
  Check(S.Read(D),'Updated snapshot');
  Check(D.Router.FunctionalHealth='Unhealthy','Updated health');
  Check(D.Router.Liveness='Alive','Independent liveness');
  Check(D.Revision=2,'Revision increments');
  Check(S.SetFunctionalHealth('demo-router','Unhealthy'),'Idempotent action');
  Check(not S.SetFunctionalHealth('missing','Healthy'),'Missing asset rejected');
  Check(not S.SetFunctionalHealth('demo-router','invalid'),'Invalid health rejected');
  Check(S.Read(D),'Final snapshot');
  Check(D.Revision=2,'No-op or rejection preserves revision');
  S:=nil;
end;
procedure TLabSuite.ControlRoom;
begin AddCase(TControlTests) end;

var
  Port: Integer;
  Model: TOrmModel;
  RestServer: TRestServerFullMemory;
  Application: TLabControlMvcApplication;
  Actions: TLabControlActions;
  Http: TRestHttpServer;
  Service: ILabControlRoom;
  Events: IControlRoomEvents;
  Push: TControlRoomPush;
  ViewsFolder, PublicFolder: string;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'MVC control room'); Exit end;
  if (ParamCount <> 3) or
     (not TryStrToInt(ParamStr(1), Port)) or
     (Port < 1024) or (Port > 65535) then
  begin
    WriteLn('Usage: mvc-control-room <port> <views-folder> <public-folder>');
    Halt(2);
  end;
  ViewsFolder := ParamStr(2);
  PublicFolder := ParamStr(3);
  if not DirectoryExists(ViewsFolder) or not DirectoryExists(PublicFolder) then
  begin
    WriteLn('Missing views/public folder');
    Halt(2);
  end;

  Model := TOrmModel.Create([TOrmLabPlaceholder], 'labroom');
  try
    RestServer := TRestServerFullMemory.Create(Model, False);
    try
      Push := TControlRoomPush.Create;
      Events := Push;
      Service := TLabControlRoomService.Create(Events);
      Actions := TLabControlActions.Create(Service);
      try
        Application := TLabControlMvcApplication.Create(Service);
        try
          Application.Start(RestServer, ViewsFolder, PublicFolder);
          // L'azione mutativa NON viene registrata come GET.
          // Una webapp reale richiederebbe auth, CSRF policy e audit.
          RestServer.ServiceMethodRegister(
            'change', Actions.Change, True, [mPOST]);
          Http := TRestHttpServer.Create(
            [RestServer], RawUtf8('127.0.0.1:' + IntToStr(Port)), 4);
          try
            Push.Attach(Http.HttpServer as TWebSocketAsyncServer);
            WriteLn('Events: ws://127.0.0.1:', Port, '/labroom/events (control-room.v1)');
            WriteLn('READY mvc-control-room on 127.0.0.1:', Port);
            WriteLn('Browser: http://127.0.0.1:', Port, '/labroom/ui/default');
            WriteLn('JSON: http://127.0.0.1:', Port, '/labroom/ui/default/json');
            WriteLn('Action: POST /labroom/change');
            Flush(Output);
            ReadLn; // solo lab: Enter per terminare.
          finally
            Push.Detach;
            Http.Free;
          end;
        finally
          Application.Free;
        end;
      finally
        Actions.Free;
        Service := nil;
        Events := nil;
      end;
    finally
      RestServer.Free;
    end;
  finally
    Model.Free;
  end;
end.
