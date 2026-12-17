program NativeProcessWaitLifecycle;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, SyncObjs, BaseUnix,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  TChannel = (chOut, chErr);
  TScenario = (scControl, scOneFault, scBothFaults);
  EInjectedWaitCallback = class(Exception);

  TWaitObservation = record
    Code: Integer;
    ErrorClass, ErrorMessage: string;
  end;

  TObserver = class
  private
    FReady: TEvent;
    FFirst: TChannel;
    FScenario: TScenario;
    FData: array[TChannel] of RawByteString;
    FFault: array[TChannel] of Boolean;
    FPostFaultCalls: Integer;
    function Receive(Channel: TChannel; const Text: RawByteString): Boolean;
  public
    constructor Create(Ready: TEvent; First: TChannel; Scenario: TScenario);
    function OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
    function OnError(const Text: RawByteString; Pid: Cardinal): Boolean;
  end;

  TObservation = record
    Initial, Finished, Repeated: TWaitObservation;
    Ready, RunningAtTimeout, Released, RunningAtEnd, Reaped: Boolean;
    ChildExit, PostFaultCalls: Integer;
    FirstData, OtherData, BufferedOut, BufferedErr: RawByteString;
    FirstFault, OtherFault: Boolean;
  end;

  TWaitTests = class(TSynTestCase)
  private
    function Observe(First: TChannel; Scenario: TScenario): TObservation;
    procedure Verify(First: TChannel; Scenario: TScenario);
  published
    procedure TimeoutThenSuccess;
    procedure TimeoutThenFault;
    procedure BothFaultsStdoutFirst;
    procedure BothFaultsStderrFirst;
  end;

  TWaitSuite = class(TSynTestsLogged)
  published
    procedure WaitContracts;
  end;

const
  ChannelName: array[TChannel] of string = ('stdout', 'stderr');
  ScenarioName: array[TScenario] of string = ('control', 'one_fault', 'both_faults');

var
  ExpectMode: string;

constructor TObserver.Create(Ready: TEvent; First: TChannel;
  Scenario: TScenario);
begin
  inherited Create;
  FReady := Ready;
  FFirst := First;
  FScenario := Scenario;
end;

function TObserver.Receive(Channel: TChannel;
  const Text: RawByteString): Boolean;
begin
  if FFault[Channel] then
    Inc(FPostFaultCalls);
  FData[Channel] := FData[Channel] + Text;
  if (Channel = FFirst) and (Length(FData[Channel]) >= 5) then
  begin
    if (FScenario <> scControl) and not FFault[Channel] then
    begin
      FFault[Channel] := True;
      FReady.SetEvent;
      raise EInjectedWaitCallback.Create('synthetic first callback failure');
    end;
    FReady.SetEvent;
  end
  else if (Channel <> FFirst) and (FScenario = scBothFaults) and
          (Length(FData[Channel]) >= 5) and not FFault[Channel] then
  begin
    FFault[Channel] := True;
    raise EInjectedWaitCallback.Create('synthetic second callback failure');
  end;
  Result := True;
end;

function TObserver.OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
begin
  Result := Receive(chOut, Text);
end;

function TObserver.OnError(const Text: RawByteString; Pid: Cardinal): Boolean;
begin
  Result := Receive(chErr, Text);
end;

function ObserveWait(P: TExternalProcess; TimeoutMs: Cardinal): TWaitObservation;
begin
  Result := Default(TWaitObservation);
  Result.Code := -1;
  try
    Result.Code := P.WaitFor(TimeoutMs);
  except
    on E: Exception do
    begin
      Result.ErrorClass := E.ClassName;
      Result.ErrorMessage := E.Message;
    end;
  end;
end;

function TWaitTests.Observe(First: TChannel;
  Scenario: TScenario): TObservation;
const
  // The peer cannot finish before the caller releases it. Its only
  // executable is the local shell; no external programs or descendants.
  ChildScript =
    'if [ "$1" = stdout ]; then printf FIRST; else printf FIRST >&2; fi || exit 6; ' +
    'IFS= read -r line || exit 8; [ "$line" = release ] || exit 9; ' +
    'if [ "$1" = stdout ]; then printf SECOND && printf OTHER >&2; ' +
    'else printf SECOND >&2 && printf OTHER; fi || exit 10; exit 7';
var
  P: TExternalProcess;
  O: TObserver;
  Ready: TEvent;
  Other: TChannel;
  Pid, Status, ReapResult: LongInt;
begin
  Result := Default(TObservation);
  Result.ChildExit := -1;
  if First = chOut then
    Other := chErr
  else
    Other := chOut;
  Ready := TEvent.Create(nil, True, False, '');
  try
    O := TObserver.Create(Ready, First, Scenario);
    try
      P := TExternalProcess.Create;
      try
        P.OnOutput := O.OnOutput;
        P.OnError := O.OnError;
        if not P.Start(['/bin/sh', '-c', ChildScript, 'lab54c5',
          RawByteString(ChannelName[First])], '', '',
          RUN_PROCESS - [roStdinNull, roStderrMerge] +
          [roStdinPipe, roStderrPipe, roCloseChildren]) then
          raise Exception.Create('Synthetic peer failed to start');
        Pid := P.Pid;
        // The worker has received FIRST (and armed its fault if selected).
        // The child remains blocked on input during the first WaitFor.
        Result.Ready := Ready.WaitFor(5000) = wrSignaled;
        Result.Initial := ObserveWait(P, 100);
        Result.RunningAtTimeout := P.Running;
        Result.Released := P.WriteAndCloseStdin(RawByteString('release'#10));
        Result.Finished := ObserveWait(P, 5000);
        Result.Repeated := ObserveWait(P, 0);
        Result.RunningAtEnd := P.Running;
        Result.ChildExit := P.ExitCode;
        Result.BufferedOut := P.ReadAvailable;
        Result.BufferedErr := P.ReadErrorAvailable;
        // Only on an unexpected incomplete run: bound cleanup of our child.
        if Result.RunningAtEnd then
        begin
          P.Kill;
          ObserveWait(P, 5000);
        end;
      finally
        P.Free; // joins the worker before observer state is inspected
      end;
      // Independent POSIX oracle: a child owned by this process must no
      // longer be waitable after destruction, including roCloseChildren.
      repeat
        ReapResult := fpWaitPid(Pid, @Status, WNOHANG);
      until (ReapResult >= 0) or (fpGetErrNo <> ESysEINTR);
      Result.Reaped := (ReapResult = -1) and (fpGetErrNo = ESysECHILD);
      Result.FirstData := O.FData[First];
      Result.OtherData := O.FData[Other];
      Result.FirstFault := O.FFault[First];
      Result.OtherFault := O.FFault[Other];
      Result.PostFaultCalls := O.FPostFaultCalls;
    finally
      O.Free;
    end;
  finally
    Ready.Free;
  end;
end;

procedure TWaitTests.Verify(First: TChannel; Scenario: TScenario);
var
  R: TObservation;
  Official, Candidate: Boolean;
  ExpectedStream, Outcome: string;
begin
  R := Observe(First, Scenario);
  Check(R.Ready, 'first callback observed');
  CheckEqual(R.Initial.Code, -1, 'real initial timeout');
  CheckEqual(Length(R.Initial.ErrorClass), 0, 'timeout is not callback exception');
  Check(R.RunningAtTimeout, 'child still active before release');
  Check(R.Released, 'release delivered');
  Check(not R.RunningAtEnd, 'child completed without forced cleanup');
  CheckEqual(R.ChildExit, 7, 'nonzero child exit preserved');
  Check(R.Reaped, 'child independently verified reaped after Free');
  CheckEqual(Length(R.BufferedOut), 0, 'no duplicate stdout buffer');
  CheckEqual(Length(R.BufferedErr), 0, 'no duplicate stderr buffer');
  CheckEqual(R.PostFaultCalls, 0, 'no invocation after callback fault');
  Check(R.FirstFault = (Scenario <> scControl), 'first fault stimulus');

  if Scenario = scControl then
  begin
    Check(not R.OtherFault, 'opposite callback did not fail');
    CheckEqual(R.FirstData, RawByteString('FIRSTSECOND'), 'first stream complete');
    CheckEqual(R.OtherData, RawByteString('OTHER'), 'opposite stream complete');
    CheckEqual(R.Finished.Code, 7, 'first completed wait');
    CheckEqual(R.Repeated.Code, 7, 'repeated zero-time wait');
    Check((R.Finished.ErrorClass = '') and (R.Repeated.ErrorClass = ''),
      'no completed-wait exceptions');
    Outcome := 'CONTROL';
  end
  else
  begin
    CheckEqual(R.FirstData, RawByteString('FIRST'), 'failed stream prefix');
    // Both flags set in the frozen candidate: stdout is checked first.
    // This is characterization of its current policy, not an upstream API
    // recommendation. The two faults occur serially on one worker.
    if Scenario = scBothFaults then
      ExpectedStream := 'stdout'
    else
      ExpectedStream := ChannelName[First];
    Official := (not R.OtherFault) and (R.OtherData = '') and
      (R.Finished.Code = 7) and (R.Repeated.Code = 7) and
      (R.Finished.ErrorClass = '') and (R.Repeated.ErrorClass = '');
    Candidate := (R.OtherFault = (Scenario = scBothFaults)) and
      (R.OtherData = 'OTHER') and
      (R.Finished.Code = -1) and (R.Repeated.Code = -1) and
      (R.Finished.ErrorClass = 'EExternalProcessCallback') and
      (R.Repeated.ErrorClass = 'EExternalProcessCallback') and
      (Pos(ExpectedStream, R.Finished.ErrorMessage) > 0) and
      (R.Finished.ErrorMessage = R.Repeated.ErrorMessage);
    Outcome := 'UNEXPECTED';
    if Official then
      Outcome := 'SILENT_REPEAT_EXIT'
    else if Candidate then
      Outcome := 'REPEATED_CALLBACK_EXCEPTION';
    if ExpectMode = 'official' then
      Check(Official, 'official characterization')
    else if ExpectMode = 'candidate' then
      Check(Candidate, 'candidate repeated-wait contract')
    else
      Check(Official or Candidate, 'recognized characterization');
  end;

  WriteLn('EP01_A6_RESULT mode=', ExpectMode,
    ' scenario=', ScenarioName[Scenario], ' first=', ChannelName[First],
    ' outcome=', Outcome,
    ' initial=', R.Initial.Code, ' initial_error=', R.Initial.ErrorClass,
    ' completed=', R.Finished.Code, ' repeated=', R.Repeated.Code,
    ' exit=', R.ChildExit, ' first_fault=', Ord(R.FirstFault),
    ' other_fault=', Ord(R.OtherFault), ' first_bytes=', Length(R.FirstData),
    ' other_bytes=', Length(R.OtherData), ' reaped=', Ord(R.Reaped),
    ' running_at_timeout=', Ord(R.RunningAtTimeout),
    ' running_at_end=', Ord(R.RunningAtEnd),
    ' completed_error=', R.Finished.ErrorClass,
    ' repeated_error=', R.Repeated.ErrorClass,
    ' message=', R.Finished.ErrorMessage);
end;

procedure TWaitTests.TimeoutThenSuccess;
begin
  Verify(chOut, scControl);
end;

procedure TWaitTests.TimeoutThenFault;
begin
  Verify(chOut, scOneFault);
end;

procedure TWaitTests.BothFaultsStdoutFirst;
begin
  Verify(chOut, scBothFaults);
end;

procedure TWaitTests.BothFaultsStderrFirst;
begin
  Verify(chErr, scBothFaults);
end;

procedure TWaitSuite.WaitContracts;
begin
  AddCase(TWaitTests);
end;

begin
  ExpectMode := GetEnvironmentVariable('LAB_EP01_EXPECT');
  if ExpectMode = '' then
    ExpectMode := 'characterize';
  if (ExpectMode <> 'characterize') and (ExpectMode <> 'official') and
     (ExpectMode <> 'candidate') then
    raise Exception.Create('Invalid LAB_EP01_EXPECT');
  RunNativeSuite(TWaitSuite, 'Lab 54C5 - Process wait lifecycle');
end.
