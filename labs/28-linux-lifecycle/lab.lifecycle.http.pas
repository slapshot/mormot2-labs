unit lab.lifecycle.http;
{$mode delphi}{$H+}
interface
uses mormot.net.http,lab.lifecycle.gate;
type
  // Adapter non proprietario del gate. Vive piu' a lungo di THttpServer.
  TLifecycleHttp=class
  private
    FGate:TDrainGate;
    FWorkMs:Integer;
  public
    constructor Create(Gate:TDrainGate;WorkMs:Integer);
    function Handle(Ctxt:THttpServerRequestAbstract):Cardinal;
    procedure AfterResponse(var Context:TOnHttpServerAfterResponseContext);
  end;
implementation
uses SysUtils,mormot.core.base;
constructor TLifecycleHttp.Create(Gate:TDrainGate;WorkMs:Integer);
begin
  inherited Create;
  FGate:=Gate; FWorkMs:=WorkMs;
end;
function TLifecycleHttp.Handle(Ctxt:THttpServerRequestAbstract):Cardinal;
var S:TDrainSnapshot;
begin
  Ctxt.OutContentType:='application/json; charset=utf-8';
  if Ctxt.Method<>'GET' then
  begin
    Ctxt.OutCustomHeaders:='Allow: GET';
    Ctxt.OutContent:='{"error":"method_not_allowed"}'; Exit(405)
  end;
  if Ctxt.Url='/live' then
  begin Ctxt.OutContent:='{"live":true}'; Exit(200) end;
  if Ctxt.Url='/ready' then
  begin
    S:=FGate.Snapshot;
    if S.Draining then
    begin Ctxt.OutContent:='{"ready":false}'; Exit(503) end;
    Ctxt.OutContent:='{"ready":true}'; Exit(200)
  end;
  if Ctxt.Url='/status' then
  begin
    S:=FGate.Snapshot;
    // Snapshot coerente, non contatori letti separatamente senza lock.
    Ctxt.OutContent:=RawUtf8(Format(
      '{"draining":%d,"accepted":%d,"finished":%d,"responses":%d,"rejected":%d}',
      [Ord(S.Draining),S.Accepted,S.Finished,S.Responses,S.Rejected]));
    Exit(200)
  end;
  if Ctxt.Url='/work' then
  begin
    if not FGate.TryEnter then
    begin Ctxt.OutContent:='{"error":"not_admitted"}'; Exit(503) end;
    try
      // Lavoro sintetico a durata bounded, non un job reale ne' CPU benchmark.
      Sleep(FWorkMs);
      Ctxt.OutContent:='{"result":42}';
      Result:=200;
    finally FGate.Finish end;
    Exit;
  end;
  Ctxt.OutContent:='{"error":"not_found"}'; Result:=404;
end;
procedure TLifecycleHttp.AfterResponse(var Context:TOnHttpServerAfterResponseContext);
begin
  // Hook invocato dopo il tentativo di invio, non prova di ricezione TCP.
  // Conta esclusivamente le risposte 200 di /work ammesse dal gate.
  // Context.Url e' un RawUtf8 borrowed valido solo durante la callback.
  if (Context.StatusCode=200) and (Context.Url<>nil) and
     (RawUtf8(Context.Url)='/work') then
    FGate.ResponseCompleted;
end;
end.
