program LabMvcAppHeadless;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils, mormot.core.test,
  lab.native.runner,
  lab.control.contracts,
  lab.control.application;

type
  TEventProbe = class(TInterfacedObject, IControlRoomEvents)
  public
    Count, LastRevision: Integer;
    Fail: Boolean;
    procedure Changed(const Event: TControlRoomChanged);
  end;

  TIsolationTests = class(TSynTestCase)
  published
    procedure IndependentCallers;
    procedure SnapshotIsolation;
    procedure RejectionAndNoOp;
    procedure EventSemantics;
  end;

  TIsolationSuite = class(TSynTests)
  published
    procedure CoreIsolation;
  end;

procedure TEventProbe.Changed(const Event: TControlRoomChanged);
begin
  Inc(Count);
  LastRevision := Event.Revision;
  if Fail then raise Exception.Create('Injected subscriber failure');
end;

procedure TIsolationTests.EventSemantics;
var Probe: TEventProbe; Events: IControlRoomEvents;
    Service: ILabControlRoom; Snapshot: TLabDashboardView;
begin
  Probe := TEventProbe.Create;
  Events := Probe;
  Service := TLabControlRoomService.Create(Events);
  Check(Probe.Count = 0, 'No startup event');
  Check(Service.SetFunctionalHealth('demo-router', 'Unhealthy'), 'Mutation');
  Check(Probe.Count = 1, 'One event');
  Check(Probe.LastRevision = 2, 'Committed revision');
  Check(Service.SetFunctionalHealth('demo-router', 'Unhealthy'), 'No-op');
  Check(not Service.SetFunctionalHealth('missing', 'Healthy'), 'Rejected');
  Check(not Service.SetFunctionalHealth('demo-router', 'invalid'), 'Invalid');
  Check(Probe.Count = 1, 'No events for rejection or no-op');
  Probe.Fail := True;
  Check(Service.SetFunctionalHealth('demo-api', 'Unhealthy'),
    'Observer failure does not invalidate successful command');
  Check(Service.Read(Snapshot), 'Authoritative snapshot');
  Check(Snapshot.Revision = 3, 'Mutation remains committed');
  Check(Probe.Count = 2, 'Failure observed once');
end;

procedure TIsolationTests.IndependentCallers;
var
  Writer, Reader: ILabControlRoom;
  Before, After: TLabDashboardView;
begin
  Writer := TLabControlRoomService.Create;
  Reader := Writer;
  Check(Reader.Read(Before), 'Initial read through contract');
  Check(Writer.SetFunctionalHealth('demo-router', 'Unhealthy'),
    'Headless command through same contract as web action');
  Check(Reader.Read(After), 'Independent caller observes state');
  Check(After.Router.FunctionalHealth = 'Unhealthy', 'Health changed');
  Check(After.Router.Liveness = Before.Router.Liveness, 'Liveness independent');
  Check(After.Api.FunctionalHealth = Before.Api.FunctionalHealth,
    'Unrelated asset unchanged');
  Check(After.Revision = Before.Revision + 1, 'One logical transition');
  Writer := nil;
  Check(Reader.Read(After), 'Remaining interface keeps service alive');
end;

procedure TIsolationTests.SnapshotIsolation;
var
  Service: ILabControlRoom;
  Original, Current: TLabDashboardView;
begin
  Service := TLabControlRoomService.Create;
  Check(Service.Read(Original), 'Snapshot');
  Original.Router.FunctionalHealth := 'Unhealthy';
  Original.Router.DisplayName := 'Caller-local label';
  Original.Revision := 99;
  Check(Service.Read(Current), 'Fresh snapshot');
  Check(Current.Router.FunctionalHealth = 'Healthy', 'No model mutation');
  Check(Current.Router.DisplayName = 'Router demo', 'No label mutation');
  Check(Current.Revision = 1, 'No revision mutation');
end;

procedure TIsolationTests.RejectionAndNoOp;
var
  Service: ILabControlRoom;
  Before, After: TLabDashboardView;
begin
  Service := TLabControlRoomService.Create;
  Check(Service.Read(Before), 'Initial snapshot');
  Check(not Service.SetFunctionalHealth('unknown', 'Healthy'), 'Unknown id');
  Check(not Service.SetFunctionalHealth('demo-router', 'invalid'), 'Invalid state');
  Check(Service.SetFunctionalHealth('demo-router', 'Healthy'), 'Accepted no-op');
  Check(Service.Read(After), 'Final snapshot');
  Check(After.Revision = Before.Revision, 'No revision increment');
  Check(After.Router.FunctionalHealth = Before.Router.FunctionalHealth,
    'No state change');
end;

procedure TIsolationSuite.CoreIsolation;
begin
  AddCase(TIsolationTests);
end;

begin
  RunNativeSuite(TIsolationSuite, 'MVC-App headless isolation');
end.
