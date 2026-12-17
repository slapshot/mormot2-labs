program NativeProcessStreamIsolation;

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
    WaitError, WaitMessage: string;
    WaitCode, ChildExit, PostFaultCalls: Integer;
    AckSent, Injected, MarkerDone: Boolean;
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
  // Fixed synthetic peer. No output after FIRST until the ACK arrives.
  // DONE is written only if both subsequent writes succeed.
  ChildScript =
    'if [ "$2" = stdout ]; then printf FIRST; else printf FIRST >&2; fi || exit 6; ' +
    'IFS= read -r line || exit 7; [ "$line" = go ] || exit 8; ' +
    'if [ "$2" = stdout ]; then ' +
    'printf SECOND && printf OTHER >&2; else ' +
    'printf SECOND >&2 && printf OTHER; fi || exit 9; ' +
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
  if Trigger = skOut then
    Opposite := skErr
  else
    Opposite := skOut;
  if CreateGUID(ID) <> 0 then
    raise Exception.Create('CreateGUID failed');
  Marker := IncludeTrailingPathDelimiter(SysUtils.GetCurrentDir) +
    'stream-marker-' + GUIDToString(ID);
  try
    P := TExternalProcess.Create;
    O := nil;
    try
      O := TStreamObserver.Create(P, Trigger, Inject);
      P.OnOutput := O.OnOutput;
      P.OnError := O.OnError;
      if not P.Start(['/bin/sh', '-c', ChildScript, 'lab54c3',
        RawByteString(Marker), RawByteString(STREAM_NAME[Trigger])], '', '',
        RUN_PROCESS - [roStdinNull, roStderrMerge] +
        [roStdinPipe, roStderrPipe]) then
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
  Check(R.MarkerDone, 'peer completed both writes');
  CheckEqual(R.ChildExit, 0, 'original child exit');
  CheckEqual(Length(R.BufferedOut), 0, 'no duplicate stdout buffer');
  CheckEqual(Length(R.BufferedErr), 0, 'no duplicate stderr buffer');
  CheckEqual(R.PostFaultCalls, 0, 'failed callback not called again');
end;

procedure TIsolationTests.VerifyControl(Trigger: TStreamKind);
var
  R: TObservation;
begin
  R := Observe(Trigger, False);
  VerifyCommon(R, False);
  CheckEqual(Length(R.WaitError), 0, 'no wait exception');
  CheckEqual(R.WaitCode, 0, 'wait status');
  CheckEqual(R.TriggerData, RawByteString('FIRSTSECOND'), 'trigger stream complete');
  CheckEqual(R.OtherData, RawByteString('OTHER'), 'opposite stream complete');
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
  Official := (R.WaitError = '') and (R.WaitCode = 0) and
    (R.OtherData = '');
  Candidate := (R.WaitError = 'EExternalProcessCallback') and
    (R.WaitCode = -1) and (R.OtherData = 'OTHER') and
    (Pos(STREAM_NAME[Trigger], R.WaitMessage) > 0);
  Outcome := 'UNEXPECTED';
  if Official then
    Outcome := 'SILENT_BOTH_STREAMS_INCOMPLETE'
  else if Candidate then
    Outcome := 'REPORTED_OTHER_STREAM_COMPLETE';
  WriteLn('EP01_A3_RESULT mode=', ExpectMode,
    ' stream=', STREAM_NAME[Trigger], ' outcome=', Outcome,
    ' wait=', R.WaitCode, ' exit=', R.ChildExit,
    ' failed_stream_bytes=', Length(R.TriggerData),
    ' other_stream_bytes=', Length(R.OtherData),
    ' post_fault_calls=', R.PostFaultCalls,
    ' marker=', Ord(R.MarkerDone), ' injected=', Ord(R.Injected),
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
  RunNativeSuite(TIsolationSuite, 'Lab 54C3 - Process stream isolation');
end.
