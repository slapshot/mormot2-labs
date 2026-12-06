program LabNativeMvcHttp;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.base,
  mormot.orm.core,
  mormot.rest.memserver,
  mormot.rest.http.server,
  lab.mvc.native.contracts,
  lab.mvc.native.fake,
  lab.mvc.native.application;

type
  // Esiste solo per creare il TRest in memoria di supporto al MVC nativo.
  // Non e' il dominio né un modello esposto ai browser.
  TOrmLabPlaceholder = class(TOrm)
  private
    FName: RawUtf8;
  published
    property Name: RawUtf8 read FName write FName;
  end;

var
  Port: Integer;
  Model: TOrmModel;
  RestServer: TRestServerFullMemory;
  Application: TLabMvcApplication;
  Http: TRestHttpServer;
  Reader: ILabOverviewReader;
  TemplatesFolder: string;
begin
  // Bind a localhost anche se il caller prova a fornire un IP esterno.
  if (ParamCount <> 2) or
     (not TryStrToInt(ParamStr(1), Port)) or
     (Port < 1024) or (Port > 65535) then
  begin
    WriteLn('Usage: mvc-native-http <port 1024..65535> <absolute-views-folder>');
    Halt(2);
  end;
  TemplatesFolder := ParamStr(2);
  if not DirectoryExists(TemplatesFolder) then
  begin
    WriteLn('Views folder missing: ', TemplatesFolder);
    Halt(2);
  end;

  // Ownership rigorosa: ordine di distruzione HTTP -> MVC -> REST -> ORM.
  Model := TOrmModel.Create([TOrmLabPlaceholder], 'labmvc');
  try
    RestServer := TRestServerFullMemory.Create(Model, False);
    try
      Reader := TLabFakeOverviewReader.Create;
      Application := TLabMvcApplication.Create(Reader);
      try
        Application.Start(RestServer, TemplatesFolder);
        Http := TRestHttpServer.Create(
          [RestServer], RawUtf8('127.0.0.1:' + IntToStr(Port)), 4);
        try
          WriteLn('READY mvc-native-http on 127.0.0.1:', Port);
          WriteLn('GET /labmvc/ui/default');
          WriteLn('GET /labmvc/ui/default/json');
          Flush(Output);
          ReadLn; // solo laboratorio: NON un lifecycle daemon/systemd.
        finally
          Http.Free;
        end;
      finally
        Application.Free;
        Reader := nil;
      end;
    finally
      RestServer.Free;
    end;
  finally
    Model.Free;
  end;
end.
