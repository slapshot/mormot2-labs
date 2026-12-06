unit lab.ext.fake;

{$mode delphi}{$H+}

interface

uses
  lab.ext.contracts;

type
  // Due implementazioni indipendenti della stessa porta, niente inheritance
  // specifica per la macchina monitorata.
  TFakeSystemdProbe = class(TInterfacedObject, ILabProbe)
  private
    FCollectedAt: Int64;
  public
    constructor Create(CollectedAtUtc: Int64);
    function Collect(out Sample: TLabObservation): TLabProbeStatus;
  end;

  TFakeSampleAppProbe = class(TInterfacedObject, ILabProbe)
  private
    FCollectedAt, FValue: Int64;
  public
    constructor Create(CollectedAtUtc, Value: Int64);
    function Collect(out Sample: TLabObservation): TLabProbeStatus;
  end;

  TNoEvidenceProbe = class(TInterfacedObject, ILabProbe)
  public
    function Collect(out Sample: TLabObservation): TLabProbeStatus;
  end;

  TFailingProbe = class(TInterfacedObject, ILabProbe)
  public
    function Collect(out Sample: TLabObservation): TLabProbeStatus;
  end;

  TManualClock = class(TInterfacedObject, ILabClock)
  private
    FNow: Int64;
  public
    constructor Create(NowUtc: Int64);
    function UtcNowSeconds: Int64;
  end;

implementation

constructor TFakeSystemdProbe.Create(CollectedAtUtc: Int64);
begin
  inherited Create;
  FCollectedAt := CollectedAtUtc;
end;

function TFakeSystemdProbe.Collect(out Sample: TLabObservation): TLabProbeStatus;
begin
  Sample.MetricKey := 'linux.service.running';
  Sample.Value := 1;
  Sample.CollectedAtUtc := FCollectedAt;
  Result := psEvidence;
end;

constructor TFakeSampleAppProbe.Create(CollectedAtUtc, Value: Int64);
begin
  inherited Create;
  FCollectedAt := CollectedAtUtc;
  FValue := Value;
end;

function TFakeSampleAppProbe.Collect(out Sample: TLabObservation): TLabProbeStatus;
begin
  Sample.MetricKey := 'sampleapp.functional-health';
  Sample.Value := FValue;
  Sample.CollectedAtUtc := FCollectedAt;
  Result := psEvidence;
end;

function TNoEvidenceProbe.Collect(out Sample: TLabObservation): TLabProbeStatus;
begin
  Sample.MetricKey := '';
  Sample.Value := 0;
  Sample.CollectedAtUtc := 0;
  Result := psNoEvidence;
end;

function TFailingProbe.Collect(out Sample: TLabObservation): TLabProbeStatus;
begin
  Sample.MetricKey := '';
  Sample.Value := 0;
  Sample.CollectedAtUtc := 0;
  Result := psError;
end;

constructor TManualClock.Create(NowUtc: Int64);
begin
  inherited Create;
  FNow := NowUtc;
end;

function TManualClock.UtcNowSeconds: Int64;
begin
  Result := FNow;
end;

end.
