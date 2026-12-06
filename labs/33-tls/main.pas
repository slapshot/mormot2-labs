program Lab33Tls;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils,
  mormot.core.base, mormot.core.os,
  mormot.net.sock, mormot.net.http, mormot.net.server, mormot.net.client,
  mormot.lib.openssl11;

type
  // Il server conserva il callback borrowed: deve essere distrutto prima
  // del controller. Body immutabile, contatore atomico per thread pool.
  TLabController = class
  private
    FBody: RawByteString;
    FCount: Integer;
  public
    constructor Create(N: Integer);
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
    property Count: Integer read FCount;
  end;

procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

constructor TLabController.Create(N: Integer);
begin
  inherited Create;
  FBody := RawByteString(StringOfChar('x', N));
end;

function TLabController.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
begin
  if Ctxt.URL <> '/sample' then Exit(404);
  if Ctxt.Method <> 'GET' then Exit(405);
  InterlockedIncrement(FCount);
  Ctxt.OutContent := FBody;
  Ctxt.OutContentType := 'application/octet-stream';
  Result := 200;
end;

procedure Serve(Port, N: Integer; const Transport, Cert, Key: string);
var Controller: TLabController; Server: THttpServer;
    Options: THttpServerOptions; Command: string;
begin
  Options := [];
  if Transport = 'tls' then
  begin
    Require(OpenSslIsAvailable, 'OpenSSL unavailable');
    Require(FileExists(Cert) and FileExists(Key), 'Fixture files unavailable');
    Include(Options, hsoEnableTls);
  end
  else Require(Transport = 'http', 'Unknown transport');
  Controller := TLabController.Create(N);
  try
    Server := THttpServer.Create(RawUtf8('127.0.0.1:' + IntToStr(Port)),
      nil, nil, 'lab33', 4, 30000, Options);
    try
      Server.MaximumAllowedContentLength := 4096;
      Server.OnRequest := Controller.Handle;
      if Transport = 'tls' then
      begin
        // TLS unidirezionale: non chiedere un certificato client.
        // WaitStarted con cert/key valida la configurazione prima di READY.
        Server.WaitStarted(10, Cert, Key, '');
        Require(Server.Sock.TLS.Enabled, 'TLS initialization failed');
        WriteLn('OPENSSL ', OpenSslVersionText);
      end
      else Server.WaitStarted(10);
      WriteLn('READY Lab 33');
      Flush(Output);
      ReadLn(Command);
      Require(Command = 'stop', 'Unexpected stop command');
    finally Server.Free end;
    WriteLn('HANDLED ', Controller.Count);
  finally Controller.Free end;
end;

procedure Client(Port, N: Integer; const Ca, Host: string);
var C: THttpClientSocket; Tls: TNetTlsContext; Rejected: Boolean;
begin
  Require(OpenSslIsAvailable, 'OpenSSL unavailable');
  Require(FileExists(Ca), 'CA fixture unavailable');
  // Indirizzo trasporto loopback e identità TLS DNS sono distinti.
  // Nessun proxy, nessun DNS esterno, nessuna disabilitazione di verifica.
  Require((Host = 'localhost') or (Host = 'wrong.example'), 'Unexpected host');
  InitNetTlsContext(Tls);
  Tls.CACertificatesFile := RawUtf8(Ca);
  Tls.HostNamesCsv := RawUtf8(Host);
  Tls.IgnoreCertificateErrors := False;
  Tls.AllowDeprecatedTls := False;
  C := nil;
  Rejected := False;
  WriteLn('OPENSSL ', OpenSslVersionText);
  try
    try
      C := THttpClientSocket.Open('127.0.0.1', RawUtf8(IntToStr(Port)),
        nlTcp, 5000, True, @Tls, nil);
    except
      on E: EOpenSsl do Rejected := True;
      on E: ENetSock do Rejected := True;
    end;
    if Rejected then
    begin
      WriteLn('RESULT rejected');
      Exit;
    end;
    Require(C <> nil, 'Missing client');
    Require(C.TLS.Enabled and not C.TLS.IgnoreCertificateErrors, 'TLS required');
    C.RedirectMax := 0;
    Require(C.Get('/sample', 0) = 200, 'HTTP status');
    Require(C.Content = RawByteString(StringOfChar('x', N)), 'Body mismatch');
    Require(C.TLS.CipherName <> '', 'Missing TLS cipher');
    WriteLn('CIPHER ', C.TLS.CipherName);
    WriteLn('BYTES ', Length(C.Content));
    WriteLn('RESULT accepted');
  finally C.Free end;
end;

var Port, N: Integer; Mode: string;
begin
  ExitCode := 2;
  if (ParamCount >= 5) and TryStrToInt(ParamStr(2), Port) and
     TryStrToInt(ParamStr(3), N) and (Port >= 1024) and (Port <= 65535) and
     (N >= 1) and (N <= 65536) then
  try
    Mode := ParamStr(1);
    if (Mode = 'serve') and (ParamCount = 6) then
      Serve(Port, N, ParamStr(4), ParamStr(5), ParamStr(6))
    else if (Mode = 'client') and (ParamCount = 5) then
      Client(Port, N, ParamStr(4), ParamStr(5))
    else Halt(2);
    WriteLn('PASS Lab 33');
    ExitCode := 0;
  except on E: Exception do
    // Non loggare path di chiavi o dettagli delle eccezioni TLS.
    begin WriteLn(StdErr, 'FAIL Lab 33: ', E.ClassName); ExitCode := 1 end;
  end;
end.
