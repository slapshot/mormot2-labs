unit lab.daemon.recorder;
{$mode delphi}{$H+}
// Ordered observation log shared by runtime, daemon adapter and tests.
// Marks are echoed to stdout so the black-box harness can use them as oracle.
interface

uses
  SysUtils,
  mormot.core.base;

type
  TEventRecorder = class
  private
    fEvents: array of RawUtf8;
    fCount: PtrInt;
    fLock: TRTLCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Mark(const aEvent: RawUtf8);
    procedure Reset;
    // events whose text starts with aPrefix
    function Count(const aPrefix: RawUtf8): PtrInt;
    // 0-based index of the first exact match, -1 when absent
    function IndexOf(const aEvent: RawUtf8): PtrInt;
    // all events joined with '|', for evidence files
    function Sequence: RawUtf8;
    property EventCount: PtrInt read fCount;
  end;

var
  LabEvents: TEventRecorder;

implementation

constructor TEventRecorder.Create;
begin
  inherited Create;
  InitCriticalSection(fLock);
end;

destructor TEventRecorder.Destroy;
begin
  Reset;
  DoneCriticalSection(fLock);
  inherited Destroy;
end;

procedure TEventRecorder.Mark(const aEvent: RawUtf8);
begin
  EnterCriticalSection(fLock);
  try
    if fCount = Length(fEvents) then
    begin
      SetLength(fEvents, fCount * 2 + 64);
    end;
    fEvents[fCount] := aEvent;
    inc(fCount);
  finally
    LeaveCriticalSection(fLock);
  end;
  WriteLn('MARK ', aEvent);
  Flush(Output);
end;

procedure TEventRecorder.Reset;
begin
  EnterCriticalSection(fLock);
  try
    fCount := 0;
    SetLength(fEvents, 0);
  finally
    LeaveCriticalSection(fLock);
  end;
end;

function TEventRecorder.Count(const aPrefix: RawUtf8): PtrInt;
var
  i, n: PtrInt;
begin
  result := 0;
  n := Length(aPrefix);
  EnterCriticalSection(fLock);
  try
    for i := 0 to fCount - 1 do
    begin
      if Copy(fEvents[i], 1, n) = aPrefix then
      begin
        inc(result);
      end;
    end;
  finally
    LeaveCriticalSection(fLock);
  end;
end;

function TEventRecorder.IndexOf(const aEvent: RawUtf8): PtrInt;
var
  i: PtrInt;
begin
  result := -1;
  EnterCriticalSection(fLock);
  try
    for i := 0 to fCount - 1 do
    begin
      if fEvents[i] = aEvent then
      begin
        exit(i);
      end;
    end;
  finally
    LeaveCriticalSection(fLock);
  end;
end;

function TEventRecorder.Sequence: RawUtf8;
var
  i: PtrInt;
begin
  result := '';
  EnterCriticalSection(fLock);
  try
    for i := 0 to fCount - 1 do
    begin
      if result <> '' then
      begin
        result := result + '|';
      end;
      result := result + fEvents[i];
    end;
  finally
    LeaveCriticalSection(fLock);
  end;
end;

initialization
  LabEvents := TEventRecorder.Create;

finalization
  FreeAndNil(LabEvents);

end.
