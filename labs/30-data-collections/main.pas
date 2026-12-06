program Lab30DataCollections;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.test, lab.native.runner, lab.data.workload;
type
  TCollectionTests = class(TSynTestCase)
  private
    procedure VerifyMode(const Mode: string);
  published
    procedure Lists;
    procedure HashTables;
    procedure ResidentIdentity;
    procedure Unicode;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Collections;
  end;

procedure TCollectionTests.VerifyMode(const Mode: string);
begin
  // The actual workload checks each item and raises on any invariant violation.
  Check(RunScenario(Mode, 1), 'Singleton scenario');
  Check(RunScenario(Mode, 1000), 'Multi-element scenario');
end;

procedure TCollectionTests.Lists;
begin
  VerifyMode('dyn-list');
  VerifyMode('generic-list');
  VerifyMode('rtl-list');
end;

procedure TCollectionTests.HashTables;
begin
  VerifyMode('hashed');
  VerifyMode('hashed-grow');
  VerifyMode('dictionary');
  VerifyMode('rtl-dictionary');
end;

procedure TCollectionTests.ResidentIdentity;
begin
  VerifyMode('records');
  VerifyMode('objects');
  VerifyMode('identity');
end;

procedure TCollectionTests.Unicode;
begin
  VerifyMode('unicode');
end;

procedure TLabSuite.Collections;
begin
  AddCase(TCollectionTests);
end;

var N: Integer; Mode: string;
begin
  if (ParamCount = 1) and (ParamStr(1) = 'test') then
  begin
    RunNativeSuite(TLabSuite, 'Lab 30 - native regression');
    Exit;
  end;
  ExitCode := 2;
  if (ParamCount = 2) and TryStrToInt(ParamStr(2), N) and
     (N >= 1) and (N <= 1000000) then
  try
    Mode := ParamStr(1);
    if RunScenario(Mode, N) then
    begin
      WriteLn('PASS Lab 30');
      ExitCode := 0;
    end;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL Lab 30: ', E.Message); ExitCode := 1 end;
  end;
end.
