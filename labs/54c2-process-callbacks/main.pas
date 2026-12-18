program NativeProcessCallbackTests;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  EInjectedCallback = class(Exception);

  // The process owns the worker, not this observer. Read its fields only
  // after process destruction has joined the worker.
  TOutputObserver = class
  private
    FProcess: TExternalProcess;
    FRaiseOnce, FAckAttempted, FAckSent, FInjected: Boolean;
    FCaptured: RawByteString;
  public
    constructor Create(AProcess: TExternalProcess; ARaiseOnce: Boolean);
    function OnOutput(const Text: RawByteString; Pid: Cardinal): Boolean;
  end;

  TProbeResult = record
    Captured, Buffered: RawByteString;
    WaitError: string;
    WaitCode, ChildExit: Integer;
    CallbackOutputFailed, CallbackErrorFailed: Boolean;
    AckSent, Injected, MarkerDone: Boolean;
  end;

  TCallbackTests = class(TSynTestCase)
  private
    function ExecuteHandshake(InjectFailure: Boolean): TProbeResult;
  published
    procedure CallbackControl;
    procedure CallbackExceptionProbe;
  end;

  TCallbackSuite = class(TSynTestsLogged)
  published
    procedure ProcessCallbackContracts;
  end;

constructor TOutputObserver.Create(AProcess: TExternalProcess;
  ARaiseOnce: Boolean);
begin
  inherited Create;
  FProcess := AProcess;
  FRaiseOnce := ARaiseOnce;
end;

function TOutputObserver.OnOutput(const Text: RawByteString;
  Pid: Cardinal): Boolean;
begin
  FCaptured := FCaptured + Text;
  // The child cannot write SECOND before this ACK. Handle chunk splitting
  // without assuming that callback boundaries match writes.
  if not FAckAttempted and (Length(FCaptured) >= 5) then
  begin
    FAckAttempted := True;
    FAckSent := FProcess.Write(RawByteString('go'#10));
    if FAckSent and FRaiseOnce then
    begin
      FInjected := True;
      raise EInjectedCallback.Create('synthetic callback failure');
    end;
  end;
  // Documented: ignored by TExternalProcess (unlike RunRedirect).
  Result := True;
end;

function TCallbackTests.ExecuteHandshake(
  InjectFailure: Boolean): TProbeResult;
const
  ChildScript = 'printf FIRST || exit 6; ' +
    'IFS= read -r line || exit 7; ' +
    '[ "$line" = go ] || exit 8; ' +
    'printf SECOND || exit 9; ' +
    'printf DONE > "$1" || exit 10; exit 0';
var
  P: TExternalProcess;
  O: TOutputObserver;
  ID: TGUID;
  Marker: string;
begin
  Result := Default(TProbeResult);
  Result.WaitCode := -1;
  Result.ChildExit := -1;
  if CreateGUID(ID) <> 0 then
    raise Exception.Create('CreateGUID failed');
  Marker := IncludeTrailingPathDelimiter(SysUtils.GetCurrentDir) +
    'callback-marker-' + GUIDToString(ID);
  try
    P := TExternalProcess.Create;
    O := nil;
    try
      O := TOutputObserver.Create(P, InjectFailure);
      P.OnOutput := O.OnOutput;
      if not P.Start(['/bin/sh', '-c', ChildScript, 'lab54c2',
        RawByteString(Marker)], '', '',
        RUN_PROCESS - [roStdinNull, roStderrMerge] +
        [roStdinPipe, roStderrPipe]) then
        raise Exception.Create('Handshake child failed to start');
      try
        Result.WaitCode := P.WaitFor(5000);
      except
        on E: Exception do
          Result.WaitError := E.ClassName;
      end;
      Result.ChildExit := P.ExitCode;
      Result.CallbackOutputFailed := epcfOutput in P.CallbackFailures;
      Result.CallbackErrorFailed := epcfError in P.CallbackFailures;
      Result.Buffered := P.ReadAvailable;
    finally
      // Join first: the callback may still own its fields. Do not free the
      // observer or inspect it while the worker is active.
      try
        P.Free;
        if O <> nil then
        begin
          Result.Captured := O.FCaptured;
          Result.AckSent := O.FAckSent;
          Result.Injected := O.FInjected;
        end;
      finally
        O.Free;
      end;
    end;
    // Independent child-side marker proves that the second write succeeded,
    // even if the parent's output pump did not deliver the bytes.
    Result.MarkerDone := SysUtils.FileExists(Marker) and
      (mormot.core.os.StringFromFile(Marker) = 'DONE');
  finally
    if SysUtils.FileExists(Marker) then
      if not SysUtils.DeleteFile(Marker) then
        raise Exception.Create('Marker cleanup failed');
  end;
end;

procedure TCallbackTests.CallbackControl;
var
  R: TProbeResult;
begin
  R := ExecuteHandshake(False);
  CheckEqual(Length(R.WaitError), 0, 'no wait exception');
  Check(not R.CallbackOutputFailed, 'stdout callback healthy');
  Check(not R.CallbackErrorFailed, 'stderr callback healthy');
  CheckEqual(R.WaitCode, 0, 'wait status');
  CheckEqual(R.ChildExit, 0, 'child status');
  Check(R.AckSent, 'ACK sent by callback');
  Check(not R.Injected, 'no injected fault');
  Check(R.MarkerDone, 'child completed second write');
  CheckEqual(R.Captured, RawByteString('FIRSTSECOND'), 'all output delivered');
  CheckEqual(Length(R.Buffered), 0, 'callback replaces buffered output');
end;

procedure TCallbackTests.CallbackExceptionProbe;
var
  R: TProbeResult;
begin
  R := ExecuteHandshake(True);
  Check(R.AckSent, 'ACK sent before fault');
  Check(R.Injected, 'fault actually injected');
  Check(R.MarkerDone, 'child completed second write');
  CheckEqual(R.WaitError, '', 'WaitFor must not raise');
  CheckEqual(R.WaitCode, 0, 'original child result preserved');
  CheckEqual(R.ChildExit, 0, 'original ExitCode preserved');
  Check(R.CallbackOutputFailed, 'stdout callback failure reported');
  Check(not R.CallbackErrorFailed, 'stderr callback healthy');
  CheckEqual(R.Captured, RawByteString('FIRST'),
    'failed callback must not receive more output');
  CheckEqual(Length(R.Buffered), 0, 'callback replaces buffered output');
  WriteLn('EP01_A7_RESULT scenario=stdout_failure',
    ' wait=', R.WaitCode, ' exit=', R.ChildExit,
    ' captured_bytes=', Length(R.Captured),
    ' marker=', Ord(R.MarkerDone),
    ' injected=', Ord(R.Injected),
    ' output_failed=', Ord(R.CallbackOutputFailed),
    ' error_failed=', Ord(R.CallbackErrorFailed));
end;

procedure TCallbackSuite.ProcessCallbackContracts;
begin
  AddCase(TCallbackTests);
end;

begin
  RunNativeSuite(TCallbackSuite, 'Lab 54C2 - Process callbacks');
end.
