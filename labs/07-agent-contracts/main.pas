program Lab07AgentContracts;

{$mode delphi}{$H+}

uses
  SysUtils,
  mormot.core.base;

type
  // Il contratto del Probe è indipendente da HTTP, SQLite e TOrm.
  IProbe = interface
    ['{0E519581-B7D2-4A91-821F-D08D8C3C6901}']
    function Collect: RawUtf8;
  end;

  // Il trasporto è sostituibile: qui testeremo una falsa interruzione di rete.
  IObservationTransport = interface
    ['{7922274A-37DD-48E5-94CF-0D1705E1C026}']
    function Send(const Payload: RawUtf8): Boolean;
  end;

  THeartbeatProbe = class(TInterfacedPersistent, IProbe)
  public
    function Collect: RawUtf8;
  end;

  TUnreliableTransport = class(TInterfacedObject, IObservationTransport)
  private
    FAttempts: Integer;
  public
    function Send(const Payload: RawUtf8): Boolean;
  end;

  TAgentHost = class(TSynPersistent)
  private
    FProbe: IProbe;
    FTransport: IObservationTransport;
    FRunning: Boolean;
  public
    constructor Create(const AProbe: IProbe;
      const ATransport: IObservationTransport); reintroduce;
    procedure Start;
    procedure PollOnce;
    procedure Stop;
  end;

function THeartbeatProbe.Collect: RawUtf8;
begin
  // Payload fittizio: in questo laboratorio non misuriamo alcun host reale.
  Result := '{"metric":"linux.heartbeat","value":1}';
end;

function TUnreliableTransport.Send(const Payload: RawUtf8): Boolean;
begin
  Inc(FAttempts);
  // Il primo tentativo fallisce per verificare il confine di errore.
  Result := FAttempts > 1;
  WriteLn('Transport attempt ', FAttempts, ': ', Payload);
end;

constructor TAgentHost.Create(const AProbe: IProbe;
  const ATransport: IObservationTransport);
begin
  inherited Create;
  if (AProbe = nil) or (ATransport = nil) then
    raise Exception.Create('Agent requires probe and transport');
  FProbe := AProbe;
  FTransport := ATransport;
end;

procedure TAgentHost.Start;
begin
  if FRunning then
    raise Exception.Create('Agent already started');
  FRunning := True;
end;

procedure TAgentHost.PollOnce;
var
  Payload: RawUtf8;
begin
  if not FRunning then
    raise Exception.Create('Agent is not running');

  Payload := FProbe.Collect;
  if not FTransport.Send(Payload) then
    // Nel futuro agent questo evento passerà allo spool, non verrà scartato.
    raise Exception.Create('Simulated transport interruption');
end;

procedure TAgentHost.Stop;
begin
  FRunning := False;
end;

var
  Host: TAgentHost;
  FailedAsExpected: Boolean;
begin
  // Il runner mantiene riferimenti interfaccia; non libera i collaboratori.
  Host := TAgentHost.Create(THeartbeatProbe.Create,
    TUnreliableTransport.Create);
  try
    Host.Start;
    FailedAsExpected := False;
    try
      Host.PollOnce;
    except
      on E: Exception do
      begin
        FailedAsExpected := True;
        WriteLn('Expected first failure: ', E.Message);
      end;
    end;
    if not FailedAsExpected then
      raise Exception.Create('Failure simulation was not triggered');

    // Il secondo tentativo riesce; non è ancora una coda persistente.
    Host.PollOnce;
    Host.Stop;
    WriteLn('PASS Lab 07: agent contracts and lifecycle without network');
  finally
    Host.Free;
  end;
end.
