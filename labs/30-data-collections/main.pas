program Lab30DataCollections;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, lab.data.workload;
var N: Integer; Mode: string;
begin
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
