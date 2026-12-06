program Lab29B1DiagnosticContext;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils, BaseUnix, mormot.core.test, lab.native.runner, mormot.core.base, mormot.core.os,
  mormot.core.log, mormot.net.server, lab.diag.operation, lab.diag.http;

procedure Configure(Scopes: Boolean);
begin
  with TLabTraceLog.Family do
  begin
    DestinationPath := GetCurrentDir;
    CustomFileName := 'lab29b-native';
    IncludeComputerNameInFileName := False;
    IncludeUserNameInFileName := False;
    FileExistsAction := acOverwrite;
    PerThreadLog := ptIdentifiedInOneFile;
    RotateFileCount := 0;
    HighResolutionTimestamp := True;
    BufferSize := 8192;
    AutoFlushTimeOut := 0;
    EchoToConsole := [];
    LevelStackTrace := [];
    LevelSysInfo := [];
    // Non abilitare intercettazione globale sllException/sllExceptionOS:
    // potrebbe registrare messaggi sensibili prima del nostro handler.
    if Scopes then Level := [sllEnter, sllLeave, sllInfo, sllError]
    else Level := [sllInfo, sllError];
  end;
end;

procedure Serve(Port: Integer; Scopes: Boolean);
var Op: TDiagnosticOperation; Adapter: TDiagnosticHttp;
    Server: THttpServer; L: TSynLog;
begin
  Configure(Scopes);
  L := TLabTraceLog.Add; // borrowed, non Free
  SynDaemonIntercept;
  Op := TDiagnosticOperation.Create;
  try
    Adapter := TDiagnosticHttp.Create(Op);
    try
      Server := THttpServer.Create(RawUtf8('127.0.0.1:'+IntToStr(Port)),
        nil,nil,'lab29b1',4,0);
      try
        Server.OnRequest := Adapter.Handle;
        Server.WaitStarted(5);
        WriteLn('READY Lab 29B1'); Flush(Output);
        // Runner invia SIGTERM solo dopo tutte le risposte.
        // Nessuna promessa di drain di richieste in volo in questo lab.
        while SynDaemonTerminated = 0 do Sleep(10);
        Server.Shutdown;
      finally Server.Free end;
    finally Adapter.Free end;
  finally Op.Free end;
  if (SynDaemonTerminated <> SIGTERM) and
     (SynDaemonTerminated <> SIGINT) then
    raise Exception.Create('Unexpected stop signal');
  // Solo a thread HTTP arrestati: chiudere il file per l'oracle.
  L.Flush(False);
  L.CloseLogFile;
  WriteLn('PASS Lab 29B1');
end;

type
  TDiagnosticTests=class(TSynTestCase)
  published
    procedure Outcomes;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Diagnostics;
  end;
procedure TDiagnosticTests.Outcomes;
var Op:TDiagnosticOperation;
begin
  TLabTraceLog.Family.Level:=[];
  Op:=TDiagnosticOperation.Create;
  try
    Check(Op.Execute(1,okSuccess)=orSuccess,'Success');
    Check(Op.Execute(2,okFailure)=orFailed,'Handled failure');
    Check(Op.Execute(3,okSuccess)=orSuccess,'Recovery');
  finally Op.Free end;
end;
procedure TLabSuite.Diagnostics;
begin AddCase(TDiagnosticTests) end;
function Run: Integer;
var Port: Integer;
begin
  Result := 2;
  if (ParamCount <> 3) or (ParamStr(1) <> 'serve') or
     not TryStrToInt(ParamStr(2), Port) or (Port < 1024) or (Port > 65535) or
     ((ParamStr(3) <> 'scope') and (ParamStr(3) <> 'filtered')) then Exit;
  try
    Serve(Port, ParamStr(3) = 'scope');
    Result := 0;
  except
    // Non stampare messaggi arbitrari, nemmeno su stderr.
    on E: Exception do
    begin WriteLn(StdErr, 'FAIL Lab 29B1'); Result := 1 end;
  end;
end;

begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 29B1 - diagnostics')
  else ExitCode:=Run;
end.
