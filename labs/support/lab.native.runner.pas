unit lab.native.runner;
{$mode delphi}{$H+}
interface
uses mormot.core.test;
type
  TNativeSuiteClass = class of TSynTests;
// Direct invocation avoids interpreting a lab's "test" argument as a filename.
procedure RunNativeSuite(SuiteClass: TNativeSuiteClass; const Name: string);
implementation
uses mormot.core.os;
procedure RunNativeSuite(SuiteClass: TNativeSuiteClass; const Name: string);
var Suite: TSynTests; Good: Boolean;
begin
  RunFromSynTests := True;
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
