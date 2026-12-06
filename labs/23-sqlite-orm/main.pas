program Lab23SqliteOrm;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, lab.temp.db, mormot.db.raw.sqlite3.static,
  lab.sqlite.contracts, lab.sqlite.store;

// CLI: ogni invocazione scrive una fixture nuova, nessun database reale.
function Usage: Integer;
begin
  WriteLn('Uso: 23-sqlite-orm mode dbfile rows chunk full|normal|off [rollback|duplicate]');
  Result := 2;
end;

type
  TSqliteTests = class(TSynTestCase)
  published
    procedure WriteModes;
    procedure Rollback;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TSqliteTests.WriteModes;
var Mode:TWriteMode; Tmp:TLabTempDb; S:TLabSqliteStore; Rows:TLabRows; M:TWriteMetrics; Chunk:Integer;
begin
  Rows:=MakeRows(37);
  for Mode:=Low(Mode) to High(Mode) do begin
    Tmp:=TLabTempDb.Create;
    try
      S:=TLabSqliteStore.Create(Tmp.Path,duFull);
      try
        if Mode=wmOrmAuto then Chunk:=1 else Chunk:=7;
        M:=S.WriteRows(Rows,Mode,Chunk,False);
        Check(M.Rows=37,'All rows written');
        Check(M.Chunks=(37+Chunk-1) div Chunk,'Chunk count');
      finally S.Free end;
      Check(Tmp.Cleanup,'Temporary storage removed');
    finally Tmp.Free end;
  end;
end;
procedure TSqliteTests.Rollback;
var Tmp:TLabTempDb; S:TLabSqliteStore; Rows:TLabRows; M:TWriteMetrics; Raised:Boolean;
begin
  Rows:=MakeRows(7);
  Tmp:=TLabTempDb.Create;
  try
    S:=TLabSqliteStore.Create(Tmp.Path,duFull);
    try
      Raised:=False;
      try M:=S.WriteRows(Rows,wmOrm,7,True)
      except on E:Exception do Raised:=E.Message='Injected rollback before commit' end;
      Check(Raised,'Expected injected rollback');
      M:=S.WriteRows(Rows,wmOrm,7,False);
      Check(M.Rows=7,'Same unique keys accepted after rollback');
    finally S.Free end;
    Check(Tmp.Cleanup,'Temporary storage removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Storage;
begin AddCase(TSqliteTests) end;

function Run: Integer;
var
  Mode: TWriteMode;
  Durability: TDurability;
  Count, Chunk: Integer;
  Rows: TLabRows;
  Store: TLabSqliteStore;
  M: TWriteMetrics;
  Fault: string;
begin
  if (ParamCount < 5) or (ParamCount > 6) then Exit(Usage);
  if not ParseMode(ParamStr(1), Mode) or
     not TryStrToInt(ParamStr(3), Count) or
     not TryStrToInt(ParamStr(4), Chunk) or
     not ParseDurability(ParamStr(5), Durability) then Exit(Usage);
  if (Count < 1) or (Count > 1000000) or
     (Chunk < 1) or (Chunk > Count) or (Chunk > 10000) then Exit(Usage);
  Fault := ParamStr(6);
  if (Fault <> '') and (Fault <> 'rollback') and (Fault <> 'duplicate') then Exit(Usage);
  if (Mode = wmOrmAuto) and ((Chunk <> 1) or (Fault <> '')) then Exit(Usage);
  if (Fault <> '') and ((Count <> Chunk) or (Count < 2)) then Exit(Usage);
  Rows := MakeRows(Count);
  if Fault = 'duplicate' then Rows[Count-1].SeqNo := Rows[0].SeqNo;
  try
    Store := TLabSqliteStore.Create(ParamStr(2), Durability);
    try
      Store.ReportSettings;
      M := Store.WriteRows(Rows, Mode, Chunk, Fault = 'rollback');
      if Fault <> '' then raise Exception.Create('FAULT NOT REJECTED');
      WriteLn('RESULT mode=', ParamStr(1), ' rows=', M.Rows,
        ' chunks=', M.Chunks, ' elapsed_us=', M.ElapsedUs,
        ' commit_us=', M.CommitUs, ' commit_max_us=', M.CommitMaxUs);
    finally
      Store.Free;
    end;
    Result := 0;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message);
      Result := 1;
    end;
  end;
end;

begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23 - storage')
  else ExitCode:=Run;
end.
