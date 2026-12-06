program Lab14PascalClient;

{$mode delphi}{$H+}

// Consumer autonomo: compila separatamente dal Lab 13, comunica solo HTTP/JSON.
// Il server è sempre raggiunto via loopback; nessun indirizzo esterno da CLI.
uses
  cthreads,
  SysUtils,
  Variants,
  mormot.core.base,
  mormot.core.json,
  mormot.core.data,
  mormot.core.variants,
  mormot.net.sock,
  mormot.net.client;

const
  MAX_PORT = 65535;
  MIN_PORT = 1024;

function IsOneOf(const Value: RawUtf8;
  const Options: array of RawUtf8): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(Options) to High(Options) do
    if Value = Options[I] then
      Exit(True);
end;

function JsonDocument(const Content: RawUtf8; out Doc: Variant;
  out Fields: PDocVariantData): Boolean;
begin
  Fields := nil;
  Result := False;
  if not IsValidJson(Content, True) then
    Exit;
  // Nel pin le opzioni dvo* sono dichiarate in mormot.core.data.
  // Le importiamo direttamente per preservare esattamente la semantica
  // case-sensitive + null per i campi mancanti, senza altri flag.
  Doc := TDocVariant.NewJson(Content, [dvoNameCaseSensitive,
    dvoReturnNullForUnknownProperty]);
  Result := _SafeObject(Doc, Fields);
end;

function RunClient: Integer;
var
  Port, HttpStatus: Integer;
  Mode: string;
  AssetId: RawUtf8;
  Address, Body: RawUtf8;
  Content: RawByteString;
  Client: THttpClientSocket;
  Doc, Nested: Variant;
  Fields, ErrorFields: PDocVariantData;
  Code, Liveness, Functional, Admin: RawUtf8;
  LastAt: Int64;
begin
  Result := 2;
  if (ParamCount < 2) or (ParamCount > 3) or
     (not TryStrToInt(ParamStr(1), Port)) or
     (Port < MIN_PORT) or (Port > MAX_PORT) then
  begin
    WriteLn('Usage: 14-multiclient <port 1024..65535> service | asset <id>');
    Exit;
  end;

  Mode := ParamStr(2);
  if (Mode = 'service') and (ParamCount = 2) then
    Address := '/api/v1/health'
  else if (Mode = 'asset') and (ParamCount = 3) then
  begin
    AssetId := RawUtf8(ParamStr(3));
    // È il server a validare il vero schema del public ID; non
    // contaminiamo il client con una policy del dominio.
    if (Length(AssetId) = 0) or (Length(AssetId) > 128) or
       (Pos('/', AssetId) > 0) or (Pos('?', AssetId) > 0) or
       (Pos('#', AssetId) > 0) or (Pos('%', AssetId) > 0) then
    begin
      WriteLn('Usage: 14-multiclient <port 1024..65535> service | asset <id>');
      Exit;
    end;
    Address := '/api/v1/assets/' + AssetId + '/health';
  end
  else
  begin
    WriteLn('Usage: 14-multiclient <port 1024..65535> service | asset <id>');
    Exit;
  end;

  HttpStatus := 0;
  // HttpGet() del pin elimina il corpo su HTTP 4xx: per leggere
  // l'envelope di errore serve THttpClientSocket.Get + Content.
  // OpenHttp torna nil su errore e il controller possiede il socket.
  Client := OpenHttp('127.0.0.1', RawUtf8(IntToStr(Port)),
    False, nlTcp, '', 2000);
  if Client = nil then
  begin
    WriteLn('ERROR,PASCAL,transport_or_parser');
    Exit(5);
  end;
  try
    Client.RedirectMax := 0; // no redirect fuori dal loopback
    HttpStatus := Client.Get(Address);
    Content := Client.Content; // anche quando lo status e' 4xx
  finally
    Client.Free;
  end;
  Body := RawUtf8(Content);
  if not JsonDocument(Body, Doc, Fields) then
  begin
    WriteLn('ERROR,PASCAL,invalid_json');
    Exit(5);
  end;

  if HttpStatus <> 200 then
  begin
    Code := 'invalid_error';
    if Fields^.Count = 1 then
    begin
      Nested := Fields^.Value['error'];
      if _SafeObject(Nested, ErrorFields) and
         (ErrorFields^.Count = 2) then
        Code := ErrorFields^.U['code'];
    end;
    if Code = '' then
      Code := 'invalid_error';
    WriteLn('ERROR,PASCAL,', HttpStatus, ',', Code);
    Exit(4);
  end;

  if Mode = 'service' then
  begin
    if (Fields^.Count <> 3) or (Fields^.U['status'] <> 'ok') or
       (Fields^.U['service'] <> 'lab-service') or
       (Fields^.U['apiVersion'] <> '1') then
    begin
      WriteLn('ERROR,PASCAL,invalid_service_contract');
      Exit(5);
    end;
    WriteLn('CLIENT,PASCAL,service,ok,lab-service,1');
    Exit(0);
  end;

  if (Fields^.Count <> 5) or (Fields^.U['assetId'] <> AssetId) then
  begin
    WriteLn('ERROR,PASCAL,invalid_asset_contract');
    Exit(5);
  end;
  Liveness := Fields^.U['liveness'];
  Functional := Fields^.U['functionalHealth'];
  Admin := Fields^.U['adminMode'];
  LastAt := Fields^.I['lastObservedAtMs'];
  if not IsOneOf(Liveness, ['unknown', 'alive', 'late', 'offline']) or
     not IsOneOf(Functional, ['unknown', 'healthy', 'degraded', 'failed']) or
     not IsOneOf(Admin, ['enabled', 'maintenance', 'paused']) or
     (LastAt <= 0) then
  begin
    WriteLn('ERROR,PASCAL,invalid_asset_contract');
    Exit(5);
  end;
  WriteLn('CLIENT,PASCAL,asset,', AssetId, ',', Liveness, ',',
    Functional, ',', Admin, ',', LastAt);
  Result := 0;
end;

begin
  try
    ExitCode := RunClient;
  except
    on E: Exception do
    begin
      // Nessun dettaglio di socket/server o contenuto remoto sullo stdout
      // di un consumer; il programma demo comunica un errore generico.
      WriteLn('ERROR,PASCAL,transport_or_parser');
      ExitCode := 5;
    end;
  end;
end.
