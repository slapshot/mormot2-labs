program NativeExternalProcessTests;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, BaseUnix,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  TExternalProcessTests = class(TSynTestCase)
  published
    procedure ExitAndSeparateStreams;
    procedure LiteralArguments;
    procedure BinaryStdin;
    procedure TimeoutAndKill;
    procedure InvalidExecutable;
    procedure ChildWorkingDirectory;
  end;

  TExternalProcessSuite = class(TSynTestsLogged)
  published
    procedure ProcessContracts;
  end;

procedure TExternalProcessTests.ExitAndSeparateStreams;
var
  P: TExternalProcess;
begin
  P := TExternalProcess.Create;
  try
    Check(P.State = epsNotStarted, 'initial state');
    CheckEqual(P.ExitCode, -1, 'initial exit code');
    if not Check(P.Start(['/bin/sh', '-c',
      'printf OUT; printf ERR >&2; exit 7'], '', '',
      RUN_PROCESS - [roStderrMerge] + [roStderrPipe]),
      'start independent child') then
      Exit;
    Check(P.Pid <> 0, 'child pid');
    CheckEqual(P.WaitFor(5000), 7, 'wait returns child status');
    CheckEqual(P.ExitCode, 7, 'stored status');
    Check(P.State = epsExited, 'exited state');
    Check(not P.Running, 'not running');
    CheckEqual(P.ReadAvailable, RawByteString('OUT'), 'stdout exact');
    CheckEqual(P.ReadErrorAvailable, RawByteString('ERR'), 'stderr exact');
    CheckEqual(Length(P.ReadAvailable), 0, 'stdout consumed');
    CheckEqual(Length(P.ReadErrorAvailable), 0, 'stderr consumed');
    Check(not P.Start(['/usr/bin/true']), 'one-shot instance');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessTests.LiteralArguments;
var
  P: TExternalProcess;
begin
  P := TExternalProcess.Create;
  try
    if not Check(P.Start(['/usr/bin/printf', '<%s>'#10,
      'a b', '$HOME', '*', '"quoted"', '']),
      'explicit argv without shell') then
      Exit;
    CheckEqual(P.WaitFor(5000), 0, 'printf status');
    CheckEqual(P.ReadAvailable,
      RawByteString('<a b>'#10'<$HOME>'#10'<*>'#10'<"quoted">'#10'<>'#10),
      'literal argument boundaries');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessTests.BinaryStdin;
var
  P: TExternalProcess;
  Data, Actual: RawByteString;
  I: Integer;
begin
  SetLength(Data, 256 * 1024);
  for I := 1 to Length(Data) do
    Data[I] := AnsiChar((I - 1) and 255);
  P := TExternalProcess.Create;
  try
    P.StdinContent := Data;
    if not Check(P.Start(['/usr/bin/cat'], '', '',
      RUN_PROCESS - [roStdinNull] + [roStdinPipe]),
      'start binary echo') then
      Exit;
    CheckEqual(P.WaitFor(10000), 0, 'stdin pumped to EOF');
    Actual := P.ReadAvailable;
    CheckEqual(Length(Actual), 256 * 1024, 'exact output length');
    Check(Actual = Data, 'all binary bytes match');
    CheckEqual(Length(P.ReadAvailable), 0, 'buffer drained');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessTests.TimeoutAndKill;
var
  P: TExternalProcess;
begin
  P := TExternalProcess.Create;
  try
    // cat waits for stdin; no arbitrary Sleep to establish this state.
    if not Check(P.Start(['/usr/bin/cat'], '', '',
      RUN_PROCESS - [roStdinNull] + [roStdinPipe]),
      'start waiting child') then
      Exit;
    CheckEqual(P.WaitFor(100), -1, 'deadline expires');
    Check(P.Running, 'timeout did not terminate child');
    P.Kill;
    CheckEqual(P.WaitFor(5000), -SIGKILL, 'signal status');
    Check(not P.Running, 'child no longer running');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessTests.InvalidExecutable;
var
  P: TExternalProcess;
begin
  P := TExternalProcess.Create;
  try
    Check(not P.Start(['/dev/null/not-an-executable']), 'invalid executable');
    Check(P.State = epsFailed, 'failed state');
    Check(not P.Running, 'no running child');
    CheckEqual(P.WaitFor(100), -1, 'no exit status');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessTests.ChildWorkingDirectory;
var
  P: TExternalProcess;
  ParentDir: string;
begin
  ParentDir := SysUtils.GetCurrentDir;
  P := TExternalProcess.Create;
  try
    if not Check(P.Start(['/usr/bin/pwd'], '', '/'),
      'explicit child directory') then
      Exit;
    CheckEqual(P.WaitFor(5000), 0, 'pwd status');
    CheckEqual(P.ReadAvailable, RawByteString('/'#10), 'child cwd');
    Check(SysUtils.GetCurrentDir = ParentDir, 'parent cwd unchanged');
  finally
    P.Free;
  end;
end;

procedure TExternalProcessSuite.ProcessContracts;
begin
  AddCase(TExternalProcessTests);
end;

begin
  RunNativeSuite(TExternalProcessSuite, 'Lab 54C - Native external process');
end.
