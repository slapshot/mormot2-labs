program NativeThreadModes;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils,
  mormot.core.os, mormot.core.test, mormot.core.perf, lab.native.runner;

type
  TModeTests = class(TSynTestCase)
  private
    FThread: QWord;
    FSum: Int64;
    FCompleted: Boolean;
    procedure Worker(Sender: TObject);
    procedure Probe(Threaded, Forced: Boolean; const Mode: RawByteString);
  published
    procedure DefaultRun;
    procedure ExplicitInline;
    procedure ForcedBackground;
  end;

  TModeSuite = class(TSynTestsLogged)
  published
    procedure ThreadContracts;
  end;

procedure TModeTests.Worker(Sender: TObject);
var
  I: Integer;
  S: Int64;
begin
  FThread := QWord(mormot.core.os.GetCurrentThreadId);
  S := 0;
  for I := 1 to 100000 do
    S := S + I;
  FSum := S;
  FCompleted := True;
end;

procedure TModeTests.Probe(Threaded, Forced: Boolean;
  const Mode: RawByteString);
var
  Caller: QWord;
  Background, ExpectedMode: Boolean;
  Requested: string;
  Timer: TPrecisionTimer;
  Micros: Int64;
begin
  Caller := QWord(mormot.core.os.GetCurrentThreadId);
  FThread := 0;
  FSum := 0;
  FCompleted := False;
  Requested := GetEnvironmentVariable('LAB_MT02_EXPECT');
  ExpectedMode := Requested = 'on';
  Background := Forced or (Threaded and fOwner.MultiThread);
  Timer.Start;
  Run(Worker, Self, Mode, Threaded, False, Forced);
  if Background then
    try
      RunWait(False, 30, False);
    finally
      // Preserve state ownership after a failed bounded wait as well.
      // Outer process watchdog bounds a stuck worker.
      fBackgroundRun.RunWait(0, False);
    end;
  Micros := Timer.StopInMicroSec;
  Check((Requested = '') or
    (((Requested = 'on') or (Requested = 'off')) and
     (fOwner.MultiThread = ExpectedMode)), 'requested framework switch');
  Check(FCompleted, 'worker finished');
  Check(FThread <> 0, 'worker identity available');
  Check((FThread <> Caller) = Background, 'expected caller/worker identity');
  Check(FSum = Int64(100000) * 100001 div 2, 'independent arithmetic result');
  WriteLn('MT02_RESULT mode=', Mode,
    ' multithread=', Ord(fOwner.MultiThread), ' forced=', Ord(Forced),
    ' expected_background=', Ord(Background),
    ' actual_background=', Ord(FThread <> Caller),
    ' completed=', Ord(FCompleted), ' elapsed_us=', Micros);
end;

procedure TModeTests.DefaultRun;
begin
  Probe(True, False, 'default');
end;

procedure TModeTests.ExplicitInline;
begin
  Probe(False, False, 'inline');
end;

procedure TModeTests.ForcedBackground;
begin
  Probe(True, True, 'forced');
end;

procedure TModeSuite.ThreadContracts;
begin
  AddCase(TModeTests);
end;

begin
  RunNativeSuite(TModeSuite, 'Lab 54H2 - Native thread modes');
end.
