unit lab.ext.policy;

{$mode delphi}{$H+}

interface

uses
  lab.ext.contracts;

type
  // Freshness: la presenza di un evento recente non prova la salute funzionale.
  TIntervalPolicy = class(TInterfacedObject, ILabPolicy)
  private
    FMaxAge: Int64;
  public
    constructor Create(MaxAgeSeconds: Int64);
    function Evaluate(const Sample: TLabObservation; NowUtc: Int64): TLabHealth;
  end;

  // Composition: riusa la regola di freshness, aggiunge una soglia funzionale.
  TThresholdPolicy = class(TInterfacedObject, ILabPolicy)
  private
    FFreshness: ILabPolicy;
    FMinimumValue: Int64;
  public
    constructor Create(MaxAgeSeconds, MinimumValue: Int64);
    function Evaluate(const Sample: TLabObservation; NowUtc: Int64): TLabHealth;
  end;

implementation

uses
  SysUtils;

constructor TIntervalPolicy.Create(MaxAgeSeconds: Int64);
begin
  inherited Create;
  if MaxAgeSeconds <= 0 then
    raise Exception.Create('MaxAgeSeconds must be positive');
  FMaxAge := MaxAgeSeconds;
end;

function TIntervalPolicy.Evaluate(const Sample: TLabObservation;
  NowUtc: Int64): TLabHealth;
begin
  // Non attribuire Healthy a timestamp invalidi o nel futuro.
  if (Sample.CollectedAtUtc <= 0) or (NowUtc < Sample.CollectedAtUtc) then
    Exit(hsUnknown);

  if NowUtc - Sample.CollectedAtUtc > FMaxAge then
    Result := hsLate
  else
    Result := hsHealthy;
end;

constructor TThresholdPolicy.Create(MaxAgeSeconds, MinimumValue: Int64);
begin
  inherited Create;
  FFreshness := TIntervalPolicy.Create(MaxAgeSeconds);
  FMinimumValue := MinimumValue;
end;

function TThresholdPolicy.Evaluate(const Sample: TLabObservation;
  NowUtc: Int64): TLabHealth;
begin
  Result := FFreshness.Evaluate(Sample, NowUtc);
  if (Result = hsHealthy) and (Sample.Value < FMinimumValue) then
    Result := hsDegraded;
end;

end.
