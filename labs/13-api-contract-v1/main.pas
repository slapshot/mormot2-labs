program Lab13ApiContractV1;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc} // allocator selected before all other units
  SysUtils,
  mormot.core.base,
  mormot.core.test,
  mormot.net.http,
  mormot.net.server,
  mormot.net.async,
  lab.api.contracts,
  lab.api.fake,
  lab.api.presenter,
  lab.api.http;

type
  TLab13Tests = class(TSynTestCase)
  published
    procedure JsonEscapesUntrustedText;
    procedure JsonKeepsHealthDimensionsIndependent;
    procedure FakeReadModelIsDeterministic;
    procedure MissingReadModelIsRejected;
  end;

  TLab13Suite = class(TSynTests)
  published
    procedure PublicApiContracts;
  end;

procedure TLab13Tests.JsonEscapesUntrustedText;
var
  Data: TLab13AssetHealth;
  Serialized: RawJson;
begin
  Data := Default(TLab13AssetHealth);
  Data.PublicId := 'edge-"\' + #10 + 'bad';
  Data.Liveness := llUnknown;
  Data.FunctionalHealth := lhUnknown;
  Data.AdminMode := laPaused;
  Serialized := TLab13JsonPresenter.Asset(Data);
  Check(Pos('"assetId":"edge-', Serialized) > 0);
  Check(Pos('\n', Serialized) > 0, 'Newline must be JSON escaped');
  Check(Pos(#10, Serialized) = 0, 'No literal control char in JSON');
  Check(Pos('\"', Serialized) > 0, 'Quote must be JSON escaped');
end;

procedure TLab13Tests.JsonKeepsHealthDimensionsIndependent;
var
  Data: TLab13AssetHealth;
  Serialized: RawJson;
begin
  Data := Default(TLab13AssetHealth);
  Data.PublicId := 'edge-01';
  Data.Liveness := llAlive;
  Data.FunctionalHealth := lhFailed;
  Data.AdminMode := laMaintenance;
  Data.LastObservedAtMs := 1234567;
  Serialized := TLab13JsonPresenter.Asset(Data);
  Check(Pos('"liveness":"alive"', Serialized) > 0);
  Check(Pos('"functionalHealth":"failed"', Serialized) > 0);
  Check(Pos('"adminMode":"maintenance"', Serialized) > 0);
  Check(Pos('"lastObservedAtMs":1234567', Serialized) > 0);
  Check(Pos('"apiVersion":"1"', TLab13JsonPresenter.ServiceHealth) > 0);
end;

procedure TLab13Tests.FakeReadModelIsDeterministic;
var
  Reader: ILab13AssetHealthReader;
  Data: TLab13AssetHealth;
begin
  Reader := TLab13FakeReader.Create;
  Check(Reader.TryGet('edge-01', Data));
  Check(Data.Liveness = llAlive);
  Check(Data.FunctionalHealth = lhHealthy);
  Check(Data.AdminMode = laEnabled);
  Check(Reader.TryGet('edge-02', Data));
  Check(Data.Liveness = llLate);
  Check(Data.FunctionalHealth = lhDegraded);
  Check(Data.AdminMode = laMaintenance);
  Check(not Reader.TryGet('missing', Data));
  Reader := nil;
end;

procedure TLab13Tests.MissingReadModelIsRejected;
var
  Reader: ILab13AssetHealthReader;
  Controller: TLab13HttpController;
  Raised: Boolean;
begin
  Reader := nil;
  Raised := False;
  try
    Controller := TLab13HttpController.Create(Reader);
    Controller.Free;
  except
    on E: Exception do
      Raised := True;
  end;
  Check(Raised);
end;

procedure TLab13Suite.PublicApiContracts;
begin
  AddCase(TLab13Tests);
end;

// Lab 16: una sola opzione per prova, per isolare il suo effetto.
// Non esponiamo pipelining (unsafe) né combinazioni affinity/smoothing.
function ParseServerOptions(const Name: string;
  out Options: THttpServerOptions): Boolean;
begin
  Options := [];
  Result := True;
  if Name = 'baseline' then
    Exit
  else if Name = 'intern' then
    Options := [hsoHeadersInterning]
  else if Name = 'smooth' then
    Options := [hsoThreadSmooting]
  else if Name = 'affinity' then
    Options := [hsoThreadCpuAffinity]
  else if Name = 'nostats' then
    Options := [hsoNoStats]
  else
    Result := False;
end;

procedure Serve(Port: Integer; const Transport: string; Workers: Integer;
  const OptionName: string; Options: THttpServerOptions);
var
  Controller: TLab13HttpController;
  Reader: ILab13AssetHealthReader;
  Http: THttpServerSocketGeneric;
  ServerClass: THttpServerSocketGenericClass;
  Command: string;
  Address: RawUtf8;
begin
  Reader := TLab13FakeReader.Create;
  Controller := TLab13HttpController.Create(Reader);
  try
    Address := RawUtf8('127.0.0.1:' + IntToStr(Port));
    if Transport = 'async' then
      ServerClass := THttpAsyncServer
    else
      ServerClass := THttpServer;
    Http := ServerClass.Create(Address, nil, nil, 'heartbeat-lab13', Workers,
      30000, Options);
    try
      Http.MaximumAllowedContentLength := 4096;
      Http.OnRequest := Controller.Handle;
      Http.WaitStarted(10);
      WriteLn('READY lab13 127.0.0.1:', Port, ' transport=', Transport,
        ' workers=', Workers, ' options=', OptionName);
      Flush(Output);
      ReadLn(Command); // Solo lab: la produzione richiedera' SIGTERM.
    finally
      Http.Free; // Terminare i worker prima del controller.
    end;
  finally
    Controller.Free;
    Reader := nil;
  end;
end;

procedure Usage;
begin
  WriteLn('Usage: 13-api-contract-v1 [port 1024..65535 [sync|async workers 1..16 [baseline|intern|smooth|affinity|nostats]]]');
  Halt(2);
end;

var
  Port, Workers: Integer;
  Transport, OptionName: string;
  Options: THttpServerOptions;
begin
  if ParamCount = 0 then
    TLab13Suite.RunAsConsole('Heartbeat - Lab 13 versioned REST API')
  else
  begin
    if (ParamCount <> 1) and (ParamCount <> 3) and (ParamCount <> 4) then
      Usage;
    if not TryStrToInt(ParamStr(1), Port) then
      Usage;
    if (Port < 1024) or (Port > 65535) then
      Usage;
    Transport := 'sync';
    Workers := 2;
    OptionName := 'baseline';
    if ParamCount >= 3 then
    begin
      Transport := ParamStr(2);
      if (Transport <> 'sync') and (Transport <> 'async') then
        Usage;
      if not TryStrToInt(ParamStr(3), Workers) then
        Usage;
      if (Workers < 1) or (Workers > 16) then
        Usage;
    end;
    if ParamCount = 4 then
      OptionName := ParamStr(4);
    if not ParseServerOptions(OptionName, Options) then
      Usage;
    // Le opzioni del Lab 16 sono confrontate esclusivamente in async.
    if (Transport <> 'async') and (OptionName <> 'baseline') then
      Usage;
    Serve(Port, Transport, Workers, OptionName, Options);
  end;
end.
