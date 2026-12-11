program Lab53cRestMemoryBenchmark;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.base, mormot.core.os, mormot.core.text,
  mormot.core.test, lab.native.runner, mormot.orm.core,
  mormot.rest.memserver, lab.restmemory.fixture;
type
  TScaleTests = class(TSynTestCase)
  published
    procedure ExactDataset;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure MemoryReport(const Phase: string);
var F: TextFile; S: string;
begin
  AssignFile(F, '/proc/self/status');
  Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F, S);
      if (Pos('VmRSS:', S) = 1) or (Pos('VmHWM:', S) = 1) then
        WriteLn('MEMORY ', Phase, ' ', S);
    end;
  finally CloseFile(F) end;
end;
procedure RunDataset(N: Integer; Test: TSynTestCase);
var F: TMemoryFixture; R: TOrmLabMemoryItem; IDs: TIDDynArray;
    I: Integer; Started, Stopped, InsertUs, RetrieveUs, Sum: Int64;
  procedure Verify(B: Boolean; const Msg: string);
  begin
    if Test <> nil then Test.Check(B, Msg);
    RequireMemory(B, Msg);
  end;
begin
  SetLength(IDs, N);
  F := TMemoryFixture.Create;
  try
    MemoryReport('before');
    QueryPerformanceMicroSeconds(Started);
    for I := 1 to N do
      IDs[I-1] := F.Add('row-'+Int64ToUtf8(I), I);
    QueryPerformanceMicroSeconds(Stopped);
    InsertUs := Stopped-Started;
    Verify(F.Storage.Count=N, 'Exact count');
    R := TOrmLabMemoryItem.Create;
    try
      Sum := 0;
      QueryPerformanceMicroSeconds(Started);
      for I := N downto 1 do
      begin
        Verify(F.Server.Orm.Retrieve(IDs[I-1], R), 'Read ID');
        Verify(R.Amount=I, 'Exact amount');
        Verify(R.LabelText='row-'+Int64ToUtf8(I), 'Exact label');
        Inc(Sum, R.Amount);
      end;
      QueryPerformanceMicroSeconds(Stopped);
      RetrieveUs := Stopped-Started;
    finally R.Free end;
    Verify(Sum=Int64(N)*(N+1) div 2, 'Checksum');
    MemoryReport('populated');
    WriteLn('RESULT rows=', N, ' insert_us=', InsertUs, ' retrieve_us=', RetrieveUs,
      ' checksum=', Sum);
  finally F.Free end;
  MemoryReport('released');
end;
procedure TScaleTests.ExactDataset;
begin RunDataset(100, Self) end;
procedure TLabSuite.Storage;
begin AddCase(TScaleTests) end;
var N: Integer;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite, 'Lab 53C - dataset oracle')
  else if (ParamCount=2) and (ParamStr(1)='bench') and
     TryStrToInt(ParamStr(2), N) and (N>=1) and (N<=100000) then
  begin
    try
      RunDataset(N, nil);
      ExitCode:=0;
    except
      on E: Exception do
      begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode:=1 end;
    end;
  end
  else ExitCode:=2;
end.
