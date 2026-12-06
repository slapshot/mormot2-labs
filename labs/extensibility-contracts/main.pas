program LabExtensibilityContracts;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  lab.ext.contracts,
  lab.ext.policy,
  lab.ext.fake,
  lab.ext.application,
  lab.ext.registry;

type
  // I test sono nativi mORMot2 e vengono scoperti tramite published RTTI.
  TExtensibilityTests = class(TSynTestCase)
  published
    procedure ReplaceProbeWithoutChangingUseCase;
    procedure ReplacePolicyWithoutChangingUseCase;
    procedure MissingAndFailedObservationNeverHealthy;
    procedure FreshnessBoundaryAndClockSkew;
    procedure RegistryRejectsInvalidDuplicateAndFrozenKeys;
  end;

  TExtensibilitySuite = class(TSynTests)
  published
    procedure ExtensibilityContracts;
  end;

procedure TExtensibilityTests.ReplaceProbeWithoutChangingUseCase;
var
  UseCase: TMonitorUseCase;
  Run: TLabRunResult;
begin
  UseCase := TMonitorUseCase.Create(TFakeSystemdProbe.Create(100),
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.ProbeStatus = psEvidence, 'Systemd evidence must be present');
    Check(Run.Health = hsHealthy, 'Systemd evidence must be fresh');
  finally
    UseCase.Free;
  end;

  // Stessa identica classe applicativa, senza case su kind di asset.
  UseCase := TMonitorUseCase.Create(TFakeSampleAppProbe.Create(100, 42),
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('sampleapp.functional-health');
    Check(Run.ProbeStatus = psEvidence, 'SampleApp evidence must be present');
    Check(Run.Health = hsHealthy, 'SampleApp evidence must be fresh');
  finally
    UseCase.Free;
  end;
end;

procedure TExtensibilityTests.ReplacePolicyWithoutChangingUseCase;
var
  UseCase: TMonitorUseCase;
  Run: TLabRunResult;
begin
  UseCase := TMonitorUseCase.Create(TFakeSampleAppProbe.Create(100, 42),
    TThresholdPolicy.Create(10, 50), TManualClock.Create(105));
  try
    Run := UseCase.Execute('sampleapp.functional-health');
    Check(Run.Health = hsDegraded,
      'A fresh observation below threshold is degraded');
  finally
    UseCase.Free;
  end;

  UseCase := TMonitorUseCase.Create(TFakeSampleAppProbe.Create(100, 42),
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('sampleapp.functional-health');
    Check(Run.Health = hsHealthy,
      'The same evidence can be healthy for a freshness policy');
  finally
    UseCase.Free;
  end;
end;

procedure TExtensibilityTests.MissingAndFailedObservationNeverHealthy;
var
  UseCase: TMonitorUseCase;
  Run: TLabRunResult;
begin
  UseCase := TMonitorUseCase.Create(TNoEvidenceProbe.Create,
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.ProbeStatus = psNoEvidence, 'Missing evidence must be explicit');
    Check(Run.Health = hsUnknown, 'No evidence must not be healthy');
  finally
    UseCase.Free;
  end;

  UseCase := TMonitorUseCase.Create(TFailingProbe.Create,
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.ProbeStatus = psError, 'Probe error must be explicit');
    Check(Run.Health = hsUnknown, 'Probe failure must not be healthy');
  finally
    UseCase.Free;
  end;

  UseCase := TMonitorUseCase.Create(TFakeSystemdProbe.Create(100),
    TIntervalPolicy.Create(10), TManualClock.Create(105));
  try
    Run := UseCase.Execute('wrong.metric');
    Check(Run.ProbeStatus = psError, 'Unexpected metric must be rejected');
    Check(Run.Health = hsUnknown, 'Metric mismatch must not be healthy');
  finally
    UseCase.Free;
  end;
end;

procedure TExtensibilityTests.FreshnessBoundaryAndClockSkew;
var
  UseCase: TMonitorUseCase;
  Run: TLabRunResult;
begin
  UseCase := TMonitorUseCase.Create(TFakeSystemdProbe.Create(100),
    TIntervalPolicy.Create(10), TManualClock.Create(110));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.Health = hsHealthy,
      'Exact deadline is still healthy');
  finally
    UseCase.Free;
  end;

  UseCase := TMonitorUseCase.Create(TFakeSystemdProbe.Create(100),
    TIntervalPolicy.Create(10), TManualClock.Create(111));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.Health = hsLate,
      'Beyond deadline must be late');
  finally
    UseCase.Free;
  end;

  UseCase := TMonitorUseCase.Create(TFakeSystemdProbe.Create(110),
    TIntervalPolicy.Create(10), TManualClock.Create(100));
  try
    Run := UseCase.Execute('linux.service.running');
    Check(Run.Health = hsUnknown,
      'A future timestamp is not positive evidence');
  finally
    UseCase.Free;
  end;
end;

procedure TExtensibilityTests.RegistryRejectsInvalidDuplicateAndFrozenKeys;
var
  Registry: TPolicyRegistry;
  Policy: ILabPolicy;
  Rejected: Boolean;
begin
  Registry := TPolicyRegistry.Create;
  try
    Policy := TIntervalPolicy.Create(10);
    Registry.RegisterPolicy('interval.v1', Policy);
    Rejected := False;
    try
      Registry.RegisterPolicy('interval.v1', Policy);
    except
      on Exception do Rejected := True;
    end;
    Check(Rejected, 'Duplicate key must be rejected');

    Registry.Freeze;
    Check(Registry.Frozen, 'Registry must report frozen');
    Check(Registry.Resolve('interval.v1') <> nil, 'Known policy must resolve');

    Rejected := False;
    try
      Registry.Resolve('missing.key');
    except
      on Exception do Rejected := True;
    end;
    Check(Rejected, 'Unknown key must be rejected');

    Rejected := False;
    try
      Registry.RegisterPolicy('second.v1', Policy);
    except
      on Exception do Rejected := True;
    end;
    Check(Rejected, 'Frozen registry must reject registration');
  finally
    Registry.Free;
    Policy := nil;
  end;
end;

procedure TExtensibilitySuite.ExtensibilityContracts;
begin
  AddCase(TExtensibilityTests);
end;

begin
  TExtensibilitySuite.RunAsConsole('Heartbeat - extensibility contracts');
end.
