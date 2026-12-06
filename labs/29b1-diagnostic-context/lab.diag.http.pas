unit lab.diag.http;

{$mode delphi}{$H+}

interface

uses mormot.net.http, lab.diag.operation;

type
  // Adapter borrowed: il composition root mantiene viva l'operazione
  // finche' il trasporto non ha arrestato i propri thread.
  TDiagnosticHttp = class
  private
    FOperation: TDiagnosticOperation;
    FNextId: Integer;
  public
    constructor Create(AOperation: TDiagnosticOperation);
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

implementation

uses SysUtils, mormot.core.base, mormot.core.log;

constructor TDiagnosticHttp.Create(AOperation: TDiagnosticOperation);
begin
  inherited Create;
  FOperation := AOperation;
end;

function TDiagnosticHttp.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
var Id: Integer; Kind: TOperationKind;
begin
  // ID univoco nel processo per il carico bounded del lab. Non e' un
  // trace-id distribuito, segreto, autenticazione o ID globale.
  Id := InterlockedIncrement(FNextId);
  Ctxt.OutContentType := 'application/json; charset=utf-8';
  Ctxt.OutCustomHeaders := 'X-Correlation-ID: ' + RawUtf8(IntToStr(Id));
  // Non copiare header client, query, body o URL nel logger o risposta.
  if Ctxt.Method <> 'GET' then
  begin
    Ctxt.OutCustomHeaders := Ctxt.OutCustomHeaders + #13#10 + 'Allow: GET';
    Ctxt.OutContent := '{"error":"method_not_allowed"}';
    Result := 405;
  end
  else if (Ctxt.Url <> '/ok') and (Ctxt.Url <> '/fail') then
  begin
    Ctxt.OutContent := '{"error":"not_found"}';
    Result := 404;
  end
  else
  begin
    if Ctxt.Url = '/fail' then Kind := okFailure else Kind := okSuccess;
    if FOperation.Execute(Id, Kind) = orSuccess then
    begin
      Ctxt.OutContent := '{"result":42}';
      Result := 200;
    end
    else
    begin
      Ctxt.OutContent := '{"error":"operation_failed"}';
      Result := 500;
    end;
  end;
  // Solo campi numerici controllati; nessun dato della richiesta.
  TLabTraceLog.Add.Log(sllInfo, 'LAB29B_HTTP=%:%', [Id, Integer(Result)]);
end;

end.
