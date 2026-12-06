unit lab.diag.operation;

{$mode delphi}{$H+}

interface

uses mormot.core.log;

type
  // Famiglia dedicata: non accendere il logging globale del server HTTP.
  TLabTraceLog = class(TSynLog);
  TOperationKind = (okSuccess, okFailure);
  TOperationResult = (orSuccess, orFailed);

  // Caso d'uso stateless: solo identificatore generato dal server e enum.
  // Non puo' ricevere header, URL, body o messaggi di errore arbitrari.
  TDiagnosticOperation = class
  private
    procedure Work(Id: Integer; Kind: TOperationKind);
  public
    function Execute(Id: Integer; Kind: TOperationKind): TOperationResult;
  end;

implementation

// TSynLogLevel e i valori sllInfo/sllError sono dichiarati in core.base.
uses SysUtils, mormot.core.base;

type
  ELabOperationFailure = class(Exception);

procedure TDiagnosticOperation.Work(Id: Integer; Kind: TOperationKind);
var Scope: ISynLog;
begin
  // EnterLocal richiede un'interfaccia locale nil. Non copiarla, non
  // condividerla tra thread: _Release chiude lo scope sul thread corrente.
  TLabTraceLog.EnterLocal(Scope, 'LAB29B_SCOPE=inner:%', [Id]);
  if Kind = okFailure then
    raise ELabOperationFailure.Create('LAB29B_SECRET_EXCEPTION');
  // Fine naturale: il compilatore finalizza Scope e il logger emette Leave.
end;

function TDiagnosticOperation.Execute(Id: Integer;
  Kind: TOperationKind): TOperationResult;
var Scope: ISynLog;
begin
  TLabTraceLog.EnterLocal(Scope, 'LAB29B_SCOPE=outer:%', [Id]);
  try
    Work(Id, Kind);
    // Evento indipendente dall'abilitazione dello scope.
    TLabTraceLog.Add.Log(sllInfo, 'LAB29B_OUTCOME=%:ok', [Id]);
    Result := orSuccess;
  except
    on E: ELabOperationFailure do
    begin
      // L'eccezione e' uscita dal metodo Work: verifica auto-Leave
      // durante unwinding. Non serializzare E, E.Message o stack.
      TLabTraceLog.Add.Log(sllError, 'LAB29B_OUTCOME=%:failed', [Id]);
      Result := orFailed;
    end;
  end;
end;

end.
