program Lab23bSqliteRead;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, lab.temp.db, mormot.core.os, mormot.db.raw.sqlite3.static, lab.read.contracts, lab.read.store;
type
  TReadTests = class(TSynTestCase)
  published
    procedure ReadParity;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TReadTests.ReadParity;
var Tmp:TLabTempDb; S:TReadStore; Q:TQueryKind; M:TReadMode; A,B:TReadResult;
begin
  Tmp:=TLabTempDb.Create;
  try
    S:=TReadStore.Create(Tmp.Path,'base',256,False);
    try
      S.VerifyObjectText;
      for Q:=Low(Q) to High(Q) do begin
        A:=S.Read(Q,rmRaw);
        for M:=Low(M) to High(M) do
          if Supports(Q,M) then begin
            B:=S.Read(Q,M);
            Check(A.Rows=B.Rows,'Row count parity');
            Check(A.Digest=B.Digest,'Digest parity');
          end;
      end;
    finally S.Free end;
    Check(Tmp.Cleanup,'Temporary storage removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Storage;
begin AddCase(TReadTests) end;

function Run: Integer;
var Store:TReadStore; N,Reps,Round,J,K,Loops,I:Integer; Q:TQueryKind; M:TReadMode;
    ResultCache:Boolean; A,B:TReadResult; Start,Stop,Total:Int64;
begin
  Result:=2;
  if (ParamCount<>5) or not TryStrToInt(ParamStr(2),N) or
    not TryStrToInt(ParamStr(4),Reps) or (N<256) or (N>1000000) or (Reps<1) or (Reps>20) then Exit;
  if (ParamStr(5)<>'on') and (ParamStr(5)<>'off') then Exit;
  ResultCache:=ParamStr(5)='on';
  try
    Store:=TReadStore.Create(ParamStr(1),ParamStr(3),N,ResultCache);
    try
      Store.Report;
      Store.VerifyObjectText;
      for Q:=Low(Q) to High(Q) do Store.Plan(Q);
      for Round:=1 to Reps do
        for J:=0 to Ord(High(TQueryKind)) do
        begin
          Q:=TQueryKind((J+Round-1) mod (Ord(High(TQueryKind))+1));
          case Q of
            qPoint: Loops:=1000;
            qGroup: Loops:=3;
            qRange,qProjection: Loops:=10;
          else Loops:=30 end;
          for K:=0 to 2 do
          begin
            M:=TReadMode((K+Round+J) mod 3);
            if not Supports(Q,M) then Continue;
            A:=Store.Read(Q,M); // warm-up della stessa query
            Total:=0;
            for I:=1 to Loops do
            begin
              QueryPerformanceMicroSeconds(Start);
              B:=Store.Read(Q,M);
              QueryPerformanceMicroSeconds(Stop);
              Inc(Total,Stop-Start);
              if (A.Rows<>B.Rows) or (A.Digest<>B.Digest) then raise Exception.Create('Result drift');
            end;
            if Total<=0 then raise Exception.Create('Invalid timer');
            WriteLn('RESULT ',QueryNames[Q],' ',ModeNames[M],' ',Round,' ',Loops,' ',A.Rows,' ',A.Digest,' ',Total);
          end;
        end;
    finally Store.Free end;
    Result:=0;
  except
    on E:Exception do begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23b - storage')
  else ExitCode:=Run;
end.
