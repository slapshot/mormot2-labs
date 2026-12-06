program Lab23dPopulatedDb;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,
  lab.growth.contracts,lab.growth.store;
type
  TGrowthTests=class(TSynTestCase)
  published
    procedure MutationModes;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Growth;
  end;
procedure TGrowthTests.MutationModes;
var Tmp:TLabTempDb; S:TGrowthStore; Rows:TMutations; Op:TOperation; Mode:TMode; M:TMetrics;
begin
  for Op:=Low(Op) to High(Op) do
    for Mode:=Low(Mode) to High(Mode) do begin
      Tmp:=TLabTempDb.Create;
      try
        S:=TGrowthStore.Create(Tmp.Path,256,ipCompound);
        try
          Rows:=MakeMutations(256,7,Op);
          M:=S.Apply(Rows,3,Op,Mode,False);
          Check(M.Rows=7,'Mutation count');
          Check(M.Chunks=3,'Chunk count');
          S.Checkpoint;
        finally S.Free end;
        Check(Tmp.Cleanup,'Fixture removed');
      finally Tmp.Free end;
    end;
end;
procedure TLabSuite.Growth;
begin AddCase(TGrowthTests) end;

function Run:Integer;
var Store:TGrowthStore; Rows:TMutations; Seed,Count,Chunk:Integer;
    Op:TOperation; Mode:TMode; Profile:TIndexProfile; Fault,Valid:Boolean;
    M:TMetrics; Start,Stop:Int64;
begin
  Result:=2;
  if (ParamCount<7) or (ParamCount>8) then Exit;
  if not TryStrToInt(ParamStr(2),Seed) or not TryStrToInt(ParamStr(3),Count) or
     not TryStrToInt(ParamStr(4),Chunk) then Exit;
  if (Seed<0) or (Seed>10000000) or (Count<1) or (Count>100000) or
    (Chunk<1) or (Chunk>10000) then Exit;
  Valid:=False;
  for Op:=Low(TOperation) to High(TOperation) do
    if ParamStr(5)=OperationNames[Op] then begin Valid:=True; Break end;
  if not Valid then Exit;
  if (Op<>opInsert) and (Seed<Count) then Exit;
  Valid:=False;
  for Mode:=Low(TMode) to High(TMode) do
    if ParamStr(6)=ModeNames[Mode] then begin Valid:=True; Break end;
  if not Valid then Exit;
  Valid:=False;
  for Profile:=Low(TIndexProfile) to High(TIndexProfile) do
    if ParamStr(7)=IndexNames[Profile] then begin Valid:=True; Break end;
  if not Valid then Exit;
  Fault:=ParamCount=8;
  if Fault and (ParamStr(8)<>'rollback') then Exit;
  try
    QueryPerformanceMicroSeconds(Start);
    Store:=TGrowthStore.Create(ParamStr(1),Seed,Profile);
    try
      QueryPerformanceMicroSeconds(Stop);
      WriteLn('SETUP_US ',Stop-Start);
      Store.Report;
      Store.ReportSize('BEFORE');
      Rows:=MakeMutations(Seed,Count,Op);
      M:=Store.Apply(Rows,Chunk,Op,Mode,Fault);
      if Fault then raise Exception.Create('Fault not rejected');
      QueryPerformanceMicroSeconds(Start);
      Store.Checkpoint;
      QueryPerformanceMicroSeconds(Stop);
      WriteLn('CHECKPOINT_US ',Stop-Start);
      Store.ReportSize('AFTER');
      WriteLn('RESULT ',Seed,' ',Count,' ',Chunk,' ',OperationNames[Op],' ',ModeNames[Mode],' ',
        IndexNames[Profile],' ',M.Rows,' ',M.Chunks,' ',M.ElapsedUs,' ',M.CommitUs,' ',M.MaxCommitUs);
      Result:=0;
    finally Store.Free end;
  except on E:Exception do begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23d - storage')
  else ExitCode:=Run;
end.
