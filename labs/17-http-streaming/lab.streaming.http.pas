unit lab.streaming.http;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  mormot.net.http;

type
  // Il controller conosce un solo file, scelto all'avvio dall'operatore.
  // Nessun percorso derivato dalla richiesta, nessuna lettura globale in RAM.
  // Stato immutabile dopo Create: lo stesso handler puo' servire piu' thread.
  TLab17Controller = class
  private
    FFileName: TFileName;
  public
    constructor Create(const FileName: TFileName);
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

implementation

constructor TLab17Controller.Create(const FileName: TFileName);
begin
  inherited Create;
  FFileName := ExpandFileName(FileName);
  if not FileExists(FFileName) then
    raise Exception.Create('File di prova mancante');
end;

function TLab17Controller.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
begin
  Ctxt.OutCustomHeaders := 'Cache-Control: no-store';
  if Ctxt.Url = '/payload' then
  begin
    if (Ctxt.Method = 'GET') or (Ctxt.Method = 'HEAD') then
      // SetOutFile delega al framework Range, stream e ownership del file.
      // Non conserviamo lo stream e non lo liberiamo manualmente.
      Exit(Ctxt.SetOutFile(FFileName, False, 'application/octet-stream'));
    Ctxt.OutCustomHeaders := 'Cache-Control: no-store'#13#10'Allow: GET, HEAD';
    Exit(405);
  end;
  if Ctxt.Url = '/health' then
  begin
    if Ctxt.Method <> 'GET' then
    begin
      Ctxt.OutCustomHeaders := 'Cache-Control: no-store'#13#10'Allow: GET';
      Exit(405);
    end;
    Ctxt.OutContentType := 'application/json';
    Ctxt.OutContent := '{"status":"ok"}';
    Exit(200);
  end;
  Result := 404;
end;

end.
