program Lab23fBackupRecovery;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.db.raw.sqlite3.static,lab.backup.store,lab.backup.orm;
type
  TBackupTests=class(TSynTestCase)
  published
    procedure OrmBackupRestore;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Backup;
  end;
procedure TBackupTests.OrmBackupRestore;
const Names:array[0..7] of string=('source.db','source.db-wal','source.db-shm',
 'source.db-journal','backup.db','backup.db-wal','backup.db-shm','backup.db-journal');
var Tmp:TLabTempDb; Previous,Dir,P:string; I:Integer;
begin
  Tmp:=TLabTempDb.Create;
  try
    Previous:=GetCurrentDir; Dir:=ExtractFileDir(Tmp.Path);
    if not Check(SetCurrentDir(Dir),'Private fixture cwd') then Exit;
    try
      OrmSeed(37);
      if not Check(FileExists('backup.db'),'Backup exists') then Exit;
      if not Check(not FileExists('source.db-wal') and not FileExists('source.db-shm'),'Source closed') then Exit;
      if not Check(DeleteFile('source.db'),'Remove original fixture') then Exit;
      if not Check(RenameFile('backup.db','source.db'),'Promote backup') then Exit;
      OrmRestore(37);
      Check(FileExists('source.db'),'Restored fixture verified');
    finally
      SetCurrentDir(Previous);
      for I:=Low(Names) to High(Names) do begin
        P:=IncludeTrailingPathDelimiter(Dir)+Names[I];
        if FileExists(P) then Check(DeleteFile(P),'Remove owned fixture');
      end;
    end;
    Check(Tmp.Cleanup,'Temporary directory removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Backup;
begin AddCase(TBackupTests) end;

function Run:Integer;
var Lab:TBackupLab; Mode:string; N:Integer;
begin
  Result:=2;
  if ParamCount=0 then Exit;
  Mode:=ParamStr(1);
  try
    if (Mode='recover') and (ParamCount=1) then Recover
    else
    begin
      if ParamCount<>2 then Exit;
      if not TryStrToInt(ParamStr(2),N) then Exit;
      if (N<1024) or (N>5000000) then Exit;
      if not ((Mode='one') or (Mode='paged') or (Mode='full') or
        (Mode='synlz') or (Mode='offline') or (Mode='abort') or
        (Mode='crash-committed') or (Mode='crash-uncommitted') or
        (Mode='crash-backup') or (Mode='orm-seed') or (Mode='orm-restore') or
        (Mode='PASSIVE') or (Mode='FULL') or (Mode='RESTART') or (Mode='TRUNCATE')) then Exit;
      if Mode='orm-seed' then begin OrmSeed(N); Exit(0) end;
      if Mode='orm-restore' then begin OrmRestore(N); Exit(0) end;
      Lab:=TBackupLab.Create(N);
      try
        Lab.Report;
        if (Mode='crash-committed') or (Mode='crash-uncommitted') then
          Lab.CrashReady(N,Mode='crash-uncommitted')
        else if (Mode='PASSIVE') or (Mode='FULL') or (Mode='RESTART') or (Mode='TRUNCATE') then
          Lab.Checkpoint(Mode,N)
        else Lab.Backup(Mode);
      finally Lab.Free end;
    end;
    Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23f - native regression')
  else ExitCode:=Run;
end.
