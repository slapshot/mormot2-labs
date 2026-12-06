unit lab.hb.fake;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  lab.hb.domain,
  lab.hb.contracts;

type
  // I fake sono TInterfacedObject: la fixture conserva ILab* e
  // usa i riferimenti di classe solo come alias non proprietari.
  TLabFakeClock = class(TInterfacedObject, ILabClock)
  private
    FNowMs: Int64;
  public
    constructor Create(ANowMs: Int64);
    function UtcNowMs: Int64;
    procedure SetNow(ANowMs: Int64);
  end;

  TLabFakeProbe = class(TInterfacedObject, ILabProbe)
  private
    FObservation: TLabObservation;
    FFailuresRemaining: Integer;
    FCalls: Integer;
  public
    constructor Create(const AObservation: TLabObservation);
    function Collect: TLabObservation;
    procedure SetObservation(const AObservation: TLabObservation);
    procedure FailNext(Count: Integer);
    property CallCount: Integer read FCalls;
  end;

  // Simula uno scope server-side assegnato a una sola coppia, non un check
  // basato su un flag supplied nel JSON.
  TLabFakeSourceGate = class(TInterfacedObject, ILabSourceGate)
  private
    FProducerKey: string;
    FAssetKey: string;
  public
    constructor Create(const AProducerKey, AAssetKey: string);
    function Allows(const ProducerKey, AssetKey: string): Boolean;
  end;

implementation

constructor TLabFakeClock.Create(ANowMs: Int64);
begin
  inherited Create;
  FNowMs := ANowMs;
end;

function TLabFakeClock.UtcNowMs: Int64;
begin
  Result := FNowMs;
end;

procedure TLabFakeClock.SetNow(ANowMs: Int64);
begin
  FNowMs := ANowMs;
end;

constructor TLabFakeProbe.Create(const AObservation: TLabObservation);
begin
  inherited Create;
  FObservation := AObservation;
end;

function TLabFakeProbe.Collect: TLabObservation;
begin
  Inc(FCalls);
  if FFailuresRemaining > 0 then
  begin
    Dec(FFailuresRemaining);
    raise Exception.Create('Injected probe failure');
  end;
  Result := FObservation;
end;

procedure TLabFakeProbe.SetObservation(const AObservation: TLabObservation);
begin
  FObservation := AObservation;
end;

procedure TLabFakeProbe.FailNext(Count: Integer);
begin
  if Count < 0 then
    raise Exception.Create('Negative failure count');
  FFailuresRemaining := Count;
end;

constructor TLabFakeSourceGate.Create(const AProducerKey,
  AAssetKey: string);
begin
  inherited Create;
  FProducerKey := AProducerKey;
  FAssetKey := AAssetKey;
end;

function TLabFakeSourceGate.Allows(const ProducerKey, AssetKey: string): Boolean;
begin
  Result := (ProducerKey = FProducerKey) and (AssetKey = FAssetKey);
end;

end.
