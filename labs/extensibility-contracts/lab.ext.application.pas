unit lab.ext.application;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.ext.contracts;

type
  // Caso d'uso senza dipendenze da probe concreti, policy concrete o storage.
  // Ownership: tre riferimenti COM-style, gestiti da reference counting.
  TMonitorUseCase = class
  private
    FProbe: ILabProbe;
    FPolicy: ILabPolicy;
    FClock: ILabClock;
  public
    constructor Create(const Probe: ILabProbe; const Policy: ILabPolicy;
      const Clock: ILabClock);
    function Execute(const ExpectedMetric: RawUtf8): TLabRunResult;
  end;

implementation

uses
  SysUtils;

constructor TMonitorUseCase.Create(const Probe: ILabProbe;
  const Policy: ILabPolicy; const Clock: ILabClock);
begin
  inherited Create;
  if (Probe = nil) or (Policy = nil) or (Clock = nil) then
    raise Exception.Create('All monitor dependencies are required');
  FProbe := Probe;
  FPolicy := Policy;
  FClock := Clock;
end;

function TMonitorUseCase.Execute(const ExpectedMetric: RawUtf8): TLabRunResult;
var
  Sample: TLabObservation;
begin
  Result.Health := hsUnknown;
  Result.ProbeStatus := psError;

  if ExpectedMetric = '' then
    Exit;

  Result.ProbeStatus := FProbe.Collect(Sample);

  // Errore e assenza dati non diventano accidentalmente Healthy.
  if Result.ProbeStatus <> psEvidence then
    Exit;

  // Il collector non puo' sostituire la metrica attesa dal monitor.
  if Sample.MetricKey <> ExpectedMetric then
  begin
    Result.ProbeStatus := psError;
    Exit;
  end;

  Result.Health := FPolicy.Evaluate(Sample, FClock.UtcNowSeconds);
end;

end.
