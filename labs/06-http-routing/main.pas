program Lab06HttpRouting;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.base,
  mormot.net.http,
  mormot.net.server;

const
  // La porta predefinita resta quella del lab manuale.
  // I test automatici scelgono una porta locale temporanea per isolarsi.
  DEFAULT_PORT = 18098;

type
  TLabController = class
  public
    // Il callback non modifica stato condiviso, quindi è adatto a worker multipli.
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

function TLabController.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
begin
  Ctxt.OutContentType := 'application/json; charset=utf-8';

  // In un server pubblico registreremmo soltanto endpoint espliciti.
  if Ctxt.Url <> '/lab' then
  begin
    Ctxt.OutContent := '{"error":"not_found"}';
    Exit(404);
  end;

  if Ctxt.Method <> 'GET' then
  begin
    Ctxt.OutCustomHeaders := 'Allow: GET';
    Ctxt.OutContent := '{"error":"method_not_allowed"}';
    Exit(405);
  end;

  Ctxt.OutContent := '{"lab":"http-routing","status":"ok"}';
  Result := 200;
end;

var
  Http: THttpServer;
  Controller: TLabController;
  Command: string;
  Port: Integer;
  ListenAddress: RawUtf8;
begin
  // La riga di comando ammette solo una porta, mai un indirizzo arbitrario.
  // In questo modo anche i test automatici restano sempre vincolati a loopback.
  Port := DEFAULT_PORT;
  if ParamCount > 1 then
    raise Exception.Create('Usage: 06-http-routing [port]');
  if ParamCount = 1 then
  begin
    if not TryStrToInt(ParamStr(1), Port) then
      raise Exception.Create('Invalid port');
    if (Port < 1024) or (Port > 65535) then
      raise Exception.Create('Port out of allowed range');
  end;
  ListenAddress := RawUtf8('127.0.0.1:' + IntToStr(Port));

  Controller := TLabController.Create;
  try
    Http := THttpServer.Create(ListenAddress, nil, nil, 'heartbeat-lab06', 2);
    try
      // Il default mORMot2 non impone un limite al body: lo impostiamo.
      // I casi chunked/timeout/proxy saranno oggetto di un laboratorio security.
      Http.MaximumAllowedContentLength := 4096;
      Http.OnRequest := Controller.Handle;
      Http.WaitStarted(10);
      WriteLn('Lab 06: http://', ListenAddress, '/lab');
      WriteLn('Test with curl in another shell; press ENTER to stop');
      ReadLn(Command);
    finally
      // Si fermano i worker HTTP prima di distruggere il callback owner.
      Http.Free;
    end;
  finally
    Controller.Free;
  end;
end.
