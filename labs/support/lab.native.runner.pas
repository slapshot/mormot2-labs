unit lab.native.runner;
{$mode delphi}{$H+}
interface
uses mormot.core.test;
type
  TNativeSuiteClass = class of TSynTests;
// Direct invocation avoids interpreting a lab's "test" argument as a filename.
procedure RunNativeSuite(SuiteClass: TNativeSuiteClass; const Name: string);
implementation
uses mormot.core.os, mormot.core.log;
procedure RunNativeSuite(SuiteClass: TNativeSuiteClass; const Name: string);
var Suite: TSynTests; Good: Boolean;
begin
  RunFromSynTests := True;
  // Finding LAB28B-F1 at pin 18b2c462: TSynTests.DoLog(sllFail) calls
  // TSynLogTestLog.DebuggerNotify without guarding TSynLog.Add=nil when the
  // class family was never created, so the first failing Check() crashes with
  // EAccessViolation instead of reporting. Touching the family restores the
  // clean failure path (verified by isolated repro); passing suites are
  // unaffected because no TSynLog instance is created until a failure occurs.
  if TSynLog.Family = nil then
  begin
    WriteLn(StdErr, 'Cannot create the TSynLog family');
  end;
  Suite := SuiteClass.Create(Name);
  try
    Good := Suite.Run;
    WriteLn('NATIVE_RESULT assertions=', Suite.Assertions,
      ' failed=', Suite.AssertionsFailed, ' cases_failed=', Suite.FailedCount);
    if Good and (Suite.Assertions>0) and (Suite.AssertionsFailed=0) and
      (Suite.FailedCount=0) then ExitCode := 0
    else ExitCode := 1;
  finally Suite.Free end;
end;
end.
