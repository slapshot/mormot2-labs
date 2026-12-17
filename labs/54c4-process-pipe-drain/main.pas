program NativeProcessPipeDrain;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  EInjectedStreamCallback = class(Exception);
  TStreamKind = (skOut, skErr);

  TStreamObserver = class
  private
    FProcess: TExternalProcess; // borrowed until process destructor joins
    FTrigger: TStreamKind;
    FFault, FAckAttempted, FAckSent, FInjected: Boolean;
    FCaptured: array[TStreamKind] of RawByteString;
    FPostFaultCalls: Integer;
    function Receive(Kind: TStreamKind; const Text: RawByteString): Boolean;
  public
    constructor Create(AProcess: TExternalProcess; ATrigger: TStreamKind;
      AFault: Boolean);
    function OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
    function OnError(const Text: RawByteString; Pid: Cardinal): Boolean;
  end;

  TObservation = record
    TriggerData, OtherData, BufferedOut, BufferedErr: RawByteString;
    WaitError, WaitMessage, CleanupError: string;
    WaitCode, ChildExit, PostFaultCalls, CleanupCode: Integer;
    AckSent, Injected, MarkerDone, RunningBeforeCleanup,
      RunningAfterCleanup: Boolean;
  end;

  TIsolationTests = class(TSynTestCase)
  private
    function Observe(Trigger: TStreamKind; Inject: Boolean): TObservation;
    procedure VerifyCommon(const R: TObservation; Inject: Boolean);
    procedure VerifyControl(Trigger: TStreamKind);
    procedure VerifyFault(Trigger: TStreamKind);
  published
    procedure StdoutControl;
    procedure StderrControl;
    procedure StdoutFailure;
    procedure StderrFailure;
  end;

  TIsolationSuite = class(TSynTestsLogged)
  published
    procedure StreamContracts;
  end;

const
  STREAM_NAME: array[TStreamKind] of string = ('stdout', 'stderr');
  PAYLOAD_SIZE = 2 * 1024 * 1024;

var
  ExpectMode: string;

constructor TStreamObserver.Create(AProcess: TExternalProcess;
  ATrigger: TStreamKind; AFault: Boolean);
begin
  inherited Create;
  FProcess := AProcess;
  FTrigger := ATrigger;
  FFault := AFault;
end;

function TStreamObserver.Receive(Kind: TStreamKind;
  const Text: RawByteString): Boolean;
begin
  if (Kind = FTrigger) and FInjected then
    Inc(FPostFaultCalls);
  FCaptured[Kind] := FCaptured[Kind] + Text;
  // A single pump calls both observers. The peer sends no other bytes
  // until ACK, so the failing callback must finish before the next delivery.
  if (Kind = FTrigger) and not FAckAttempted and
     (Length(FCaptured[Kind]) >= 5) then
  begin
    FAckAttempted := True;
    FAckSent := FProcess.Write(RawByteString('go'#10));
    if FAckSent and FFault then
    begin
      FInjected := True;
      raise EInjectedStreamCallback.Create('synthetic callback failure');
    end;
  end;
  Result := True; // documented as ignored by TExternalProcess
end;

function TStreamObserver.OnOutput(const Text: RawByteString;
  Pid: Cardinal): Boolean;
begin
  Result := Receive(skOut, Text);
end;

function TStreamObserver.OnError(const Text: RawByteString;
  Pid: Cardinal): Boolean;
begin
  Result := Receive(skErr, Text);
end;

function TIsolationTests.Observe(Trigger: TStreamKind;
  Inject: Boolean): TObservation;
const
  // Fixed, finite binary fixture. The failed stream is written first,
  // then the opposite stream. DONE certifies both writes completed.
  ChildScript =
    'emit() { head -c 2097152 /dev/zero; }; ' +
    'if [ "$2" = stdout ]; then printf FIRST; else printf FIRST >&2; fi || exit 6; ' +
    'IFS= read -r line || exit 7; [ "$line" = go ] || exit 8; ' +
    'if [ "$2" = stdout ]; then ' +
    'emit && emit >&2; else emit >&2 && emit; fi || exit 9; ' +
    'printf DONE > "$1" || exit 10; exit 0';
var
  P: TExternalProcess;
  O: TStreamObserver;
  ID: TGUID;
  Marker: string;
  Opposite: TStreamKind;
begin
  Result := Default(TObservation);
  Result.WaitCode := -1;
  Result.ChildExit := -1;
  Result.CleanupCode := -1;
  if Trigger = skOut then
    Opposite := skErr
  else
    Opposite := skOut;
  if CreateGUID(ID) <> 0 then
    raise Exception.Create('CreateGUID failed');
  Marker := IncludeTrailingPathDelimiter(SysUtils.GetCurrentDir) +
    'drain-marker-' + GUIDToString(ID);
  try
    P := TExternalProcess.Create;
    O := nil;
    try
      O := TStreamObserver.Create(P, Trigger, Inject);
      P.OnOutput := O.OnOutput;
      P.OnError := O.OnError;
      if not P.Start(['/bin/sh', '-c', ChildScript, 'lab54c4',
        RawByteString(Marker), RawByteString(STREAM_NAME[Trigger])], '', '',
        RUN_PROCESS - [roStdinNull, roStderrMerge] +
        [roStdinPipe, roStderrPipe, roCloseChildren]) then
        raise Exception.Create('Handshake child failed to start');
      try
        Result.WaitCode := P.WaitFor(5000);
      except
        on E: Exception do
        begin
          Result.WaitError := E.ClassName;
          Result.WaitMessage := E.Message;
        end;
      end;
      Result.ChildExit := P.ExitCode;
      Result.RunningBeforeCleanup := P.Running;
      // A timeout is not termination. Clean up the owned synthetic child
      // before inspecting the final observer state.
      if Result.RunningBeforeCleanup then
      begin
        P.Kill;
        try
          Result.CleanupCode := P.WaitFor(5000);
        except
          on E: Exception do
            Result.CleanupError := E.ClassName;
        end;
      end;
      Result.RunningAfterCleanup := P.Running;
      Result.BufferedOut := P.ReadAvailable;
      Result.BufferedErr := P.ReadErrorAvailable;
    finally
      // The caller must not read observer fields before the worker joins.
      try
        P.Free;
        if O <> nil then
        begin
          Result.TriggerData := O.FCaptured[Trigger];
          Result.OtherData := O.FCaptured[Opposite];
          Result.AckSent := O.FAckSent;
          Result.Injected := O.FInjected;
          Result.PostFaultCalls := O.FPostFaultCalls;
        end;
      finally
        O.Free;
      end;
    end;
    Result.MarkerDone := SysUtils.FileExists(Marker) and
      (mormot.core.os.StringFromFile(Marker) = 'DONE');
  finally
    if SysUtils.FileExists(Marker) then
      if not SysUtils.DeleteFile(Marker) then
        raise Exception.Create('Marker cleanup failed');
  end;
end;

procedure TIsolationTests.VerifyCommon(const R: TObservation; Inject: Boolean);
begin
  Check(R.AckSent, 'ACK delivered');
  Check(R.Injected = Inject, 'fault stimulus');
  CheckEqual(Length(R.BufferedOut), 0, 'no duplicate stdout buffer');
  CheckEqual(Length(R.BufferedErr), 0, 'no duplicate stderr buffer');
  CheckEqual(R.PostFaultCalls, 0, 'failed callback not called again');
  Check(not R.RunningAfterCleanup, 'owned child no longer running');
end;

procedure TIsolationTests.VerifyControl(Trigger: TStreamKind);
var
  R: TObservation;
begin
  R := Observe(Trigger, False);
  VerifyCommon(R, False);
  CheckEqual(Length(R.WaitError), 0, 'no wait exception');
  CheckEqual(R.WaitCode, 0, 'wait status');
  CheckEqual(R.ChildExit, 0, 'child status');
  Check(R.MarkerDone, 'peer completed both writes');
  Check(not R.RunningBeforeCleanup, 'no forced cleanup needed');
  Check(R.TriggerData = RawByteString('FIRST') +
    RawByteString(StringOfChar(#0, PAYLOAD_SIZE)), 'trigger exact binary data');
  Check(R.OtherData = RawByteString(StringOfChar(#0, PAYLOAD_SIZE)),
    'opposite exact binary data');
end;

procedure TIsolationTests.VerifyFault(Trigger: TStreamKind);
var
  R: TObservation;
  Official, Candidate: Boolean;
  Outcome: string;
begin
  R := Observe(Trigger, True);
  VerifyCommon(R, True);
  CheckEqual(R.TriggerData, RawByteString('FIRST'), 'failing stream prefix');
  // Literal contract oracles, not a feature check on the framework under test.
  // Default mode characterizes the two known profiles; explicit A/B mode
  // requires the corresponding profile, including the exception class.
  Official := (R.WaitError = '') and (R.WaitCode = -1) and
    R.RunningBeforeCleanup and not R.MarkerDone and
    (R.OtherData = '') and (R.ChildExit = -1) and
    (R.CleanupCode < -1) and (R.CleanupError = '');
  Candidate := (R.WaitError = 'EExternalProcessCallback') and
    (R.WaitCode = -1) and (R.ChildExit = 0) and R.MarkerDone and
    not R.RunningBeforeCleanup and
    (R.OtherData = RawByteString(StringOfChar(#0, PAYLOAD_SIZE))) and
    (Pos(STREAM_NAME[Trigger], R.WaitMessage) > 0);
  Outcome := 'UNEXPECTED';
  if Official then
    Outcome := 'TIMEOUT_CHILD_CLEANED'
  else if Candidate then
    Outcome := 'REPORTED_FULL_OPPOSITE_DRAIN';
  WriteLn('EP01_A4_RESULT mode=', ExpectMode,
    ' stream=', STREAM_NAME[Trigger], ' outcome=', Outcome,
    ' wait=', R.WaitCode, ' exit=', R.ChildExit,
    ' failed_stream_bytes=', Length(R.TriggerData),
    ' other_stream_bytes=', Length(R.OtherData),
    ' post_fault_calls=', R.PostFaultCalls,
    ' marker=', Ord(R.MarkerDone), ' injected=', Ord(R.Injected),
    ' running_before_cleanup=', Ord(R.RunningBeforeCleanup),
    ' running_after_cleanup=', Ord(R.RunningAfterCleanup),
    ' cleanup_code=', R.CleanupCode,
    ' cleanup_error=', R.CleanupError,
    ' wait_error=', R.WaitError);
  if ExpectMode = 'official' then
    Check(Official, 'official characterization contract')
  else if ExpectMode = 'candidate' then
    Check(Candidate, 'candidate cross-stream contract')
  else
    Check(Official or Candidate, 'recognized characterization');
end;

procedure TIsolationTests.StdoutControl;
begin
  VerifyControl(skOut);
end;

procedure TIsolationTests.StderrControl;
begin
  VerifyControl(skErr);
end;

procedure TIsolationTests.StdoutFailure;
begin
  VerifyFault(skOut);
end;

procedure TIsolationTests.StderrFailure;
begin
  VerifyFault(skErr);
end;

procedure TIsolationSuite.StreamContracts;
begin
  AddCase(TIsolationTests);
end;

begin
  ExpectMode := GetEnvironmentVariable('LAB_EP01_EXPECT');
  if ExpectMode = '' then
    ExpectMode := 'characterize';
  if (ExpectMode <> 'characterize') and (ExpectMode <> 'official') and
     (ExpectMode <> 'candidate') then
    raise Exception.Create('Invalid LAB_EP01_EXPECT');
  RunNativeSuite(TIsolationSuite, 'Lab 54C4 - Process pipe drain');
end.
