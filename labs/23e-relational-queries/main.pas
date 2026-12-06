program Lab23eRelationalQueries;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,lab.join.contracts,lab.join.store;
procedure Require(B:Boolean;const Msg:string);
begin if not B then raise Exception.Create(Msg) end;
function Same(const A,B:TProjection):Boolean;
var I,J:Integer;
begin
  Result:=False;
  if (A.Count<>B.Count) or (A.Calls<>B.Calls) then Exit;
  for I:=0 to A.Count-1 do
    for J:=0 to 3 do if A.Rows[I,J]<>B.Rows[I,J] then Exit;
  Result:=True;
end;
type
  TJoinTests=class(TSynTestCase)
  published
    procedure ProjectionParity;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Queries;
  end;
procedure TJoinTests.ProjectionParity;
var Tmp:TLabTempDb; S:TJoinStore; Q:TQuery; A,B:TProjection;
begin
  Tmp:=TLabTempDb.Create;
  try
    S:=TJoinStore.Create(Tmp.Path,256,ipCompound);
    try
      S.ProbeRelation;
      for Q:=Low(Q) to High(Q) do begin
        S.Read(Q,rmRaw,A);
        S.Read(Q,rmTable,B);
        Check((A.Count>=0) and (A.Count<=MaxRows),'Projection bounds');
        Check(Same(A,B),'Projection and call count parity');
      end;
    finally S.Free end;
    Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Queries;
begin AddCase(TJoinTests) end;

function Run:Integer;
var Store:TJoinStore; N,Reps,I,J,K,Rep,Idx:Integer; Valid:Boolean;
    Profile:TIndexProfile; Q:TQuery; M:TMode;
    R,W:TProjection; Start,Stop:Int64;
begin
  Result:=2;
  if ParamCount<>4 then Exit;
  if not TryStrToInt(ParamStr(2),N) or not TryStrToInt(ParamStr(4),Reps) then Exit;
  if (N<256) or (N>5000000) or (Reps<1) or (Reps>20) then Exit;
  Valid:=False;
  for Profile:=Low(TIndexProfile) to High(TIndexProfile) do
    if ParamStr(3)=IndexNames[Profile] then begin Valid:=True; Break end;
  if not Valid then Exit;
  try
    Store:=TJoinStore.Create(ParamStr(1),N,Profile);
    try
      Store.Report; Store.ProbeRelation;
      for Q:=Low(TQuery) to High(TQuery) do Store.Plan(Q);
      for Rep:=1 to Reps do
        for K:=0 to 9 do
        begin
          // Rotazione delle 10 combinazioni; warm-up non temporizzato.
          Idx:=(K+Rep-1) mod 10;
          Q:=TQuery(Idx div 2); M:=TMode(Idx mod 2);
          Store.Read(Q,M,W);
          QueryPerformanceMicroSeconds(Start);
          Store.Read(Q,M,R);
          QueryPerformanceMicroSeconds(Stop);
          Require(Same(R,W),'Non deterministic result');
          Require(Stop>Start,'Timer resolution');
          WriteLn('RESULT ',QueryNames[Q],' ',ModeNames[M],' ',Rep,' ',R.Count,' ',R.Calls,' ',Stop-Start);
          for I:=0 to R.Count-1 do
          begin
            Write('ROW ',QueryNames[Q],' ',ModeNames[M],' ',Rep,' ',I);
            for J:=0 to 3 do Write(' ',R.Rows[I,J]);
            WriteLn;
          end;
        end;
      Result:=0;
    finally Store.Free end;
  except on E:Exception do begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23e - native regression')
  else ExitCode:=Run;
end.
