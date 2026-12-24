unit lab.daemon.runtime;
{$mode delphi}{$H+}
// Synthetic application runtime: acquires numbered resources in order,
// optionally fails after N acquisitions, releases them in reverse order.
// Owned by the daemon adapter; Stop is idempotent and tolerates never-started.
interface

uses
  SysUtils,
  mormot.core.base,
  mormot.core.text,
  lab.daemon.recorder;

type
  ELabFault = class(Exception);

  TSyntheticRuntime = class
  private
    fSlots: PtrInt;
    fAcquired: PtrInt;
    fStartCalls: PtrInt;
    fStopCalls: PtrInt;
    fRunning: boolean;
    procedure ReleaseAll(const aReason: RawUtf8);
  public
    constructor Create(aSlots: PtrInt);
    destructor Destroy; override;
    // aFaultAfter >= 0 raises ELabFault after aFaultAfter acquisitions;
    // resources already acquired are released before re-raising.
    procedure Start(aFaultAfter: PtrInt);
    procedure Stop;
    property Slots: PtrInt read fSlots;
    property Acquired: PtrInt read fAcquired;
    property StartCalls: PtrInt read fStartCalls;
    property StopCalls: PtrInt read fStopCalls;
    property Running: boolean read fRunning;
  end;

implementation

constructor TSyntheticRuntime.Create(aSlots: PtrInt);
begin
  inherited Create;
  fSlots := aSlots;
end;

destructor TSyntheticRuntime.Destroy;
begin
  if fRunning then
  begin
    Stop; // leak safety net; the adapter normally stops before freeing
    LabEvents.Mark('RUNTIME_DESTROY_RESIDUAL');
  end;
  inherited Destroy;
end;

procedure TSyntheticRuntime.ReleaseAll(const aReason: RawUtf8);
begin
  while fAcquired > 0 do
  begin
    LabEvents.Mark(FormatUtf8('% %', [aReason, fAcquired]));
    dec(fAcquired);
  end;
  fRunning := false;
end;

procedure TSyntheticRuntime.Start(aFaultAfter: PtrInt);
var
  i: PtrInt;
begin
  inc(fStartCalls);
  LabEvents.Mark(FormatUtf8('RUNTIME_START slots=% fault=%', [fSlots, aFaultAfter]));
  if fRunning then
  begin
    raise ELabFault.Create('Runtime already started');
  end;
  try
    for i := 1 to fSlots do
    begin
      if (aFaultAfter >= 0) and (i > aFaultAfter) then
      begin
        LabEvents.Mark(FormatUtf8('FAULT_POINT after=%', [aFaultAfter]));
        raise ELabFault.Create('Injected startup fault');
      end;
      inc(fAcquired);
      LabEvents.Mark(FormatUtf8('ACQUIRED %', [i]));
    end;
    fRunning := true;
    LabEvents.Mark('RUNTIME_READY');
  except
    ReleaseAll('PARTIAL_RELEASE');
    raise;
  end;
end;

procedure TSyntheticRuntime.Stop;
begin
  inc(fStopCalls);
  if fRunning then
  begin
    ReleaseAll('RELEASED');
    LabEvents.Mark('RUNTIME_STOPPED');
  end
  else
  begin
    LabEvents.Mark('RUNTIME_STOP_NOOP');
  end;
end;

end.
