program Lab17HttpStreaming;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils,
  mormot.core.base,
  mormot.net.http,
  mormot.net.server,
  mormot.net.async,
  lab.streaming.http;

// Restituisce un codice di uscita, senza interrompere la finalizzazione
// delle stringhe gestite o delle variabili locali del chiamante.
function Usage: Integer;
begin
  WriteLn('Uso: 17-http-streaming porta sync|async file-locale');
  Result := 2;
end;

function Run: Integer;
var
  Port: Integer;
  Transport, FileName, Command: string;
  Controller: TLab17Controller;
  ServerClass: THttpServerSocketGenericClass;
  Server: THttpServerSocketGeneric;
begin
  if ParamCount <> 3 then
    Exit(Usage);
  if not TryStrToInt(ParamStr(1), Port) then
    Exit(Usage);
  if (Port < 1024) or (Port > 65535) then
    Exit(Usage);
  Transport := ParamStr(2);
  if Transport = 'sync' then
    ServerClass := THttpServer
  else if Transport = 'async' then
    ServerClass := THttpAsyncServer
  else
    Exit(Usage);
  FileName := ParamStr(3);
  if not FileExists(FileName) then
    Exit(Usage);

  Controller := TLab17Controller.Create(FileName);
  try
    // Baseline: stesso pool, timeout e opzioni default per entrambi.
    // Nessun tuning dello smoothing finche' non isoliamo il trasporto.
    Server := ServerClass.Create(RawUtf8('127.0.0.1:' + IntToStr(Port)),
      nil, nil, 'heartbeat-lab17', 4);
    try
      Server.MaximumAllowedContentLength := 4096;
      Server.OnRequest := Controller.Handle;
      Server.WaitStarted(10);
      WriteLn('READY lab17 127.0.0.1:', Port, ' transport=', Transport);
      Flush(Output);
      ReadLn(Command);
    finally
      // Il controller deve sopravvivere a tutti i callback concorrenti.
      Server.Free;
    end;
  finally
    Controller.Free;
  end;
  Result := 0;
end;

begin
  // Run rientra normalmente: i tipi gestiti locali sono finalizzati
  // prima della finalizzazione delle unit e del report HeapTrc.
  ExitCode := Run;
end.
