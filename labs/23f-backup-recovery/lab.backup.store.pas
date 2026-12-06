unit lab.backup.store;
{$mode delphi}{$H+}
interface
uses mormot.db.raw.sqlite3;
type
  // Adapter esclusivamente didattico: possiede la sorgente, non il thread
  // interno mORMot. Il callback non conserva Sender ne' FailureError.
  TBackupLab=class
  private
    FSource:TSqlDatabase;
    FState:LongInt;
    FAbort:Boolean;
    FCrashBackup:Boolean;
    function Progress(Sender:TSqlDatabaseBackupThread):Boolean;
    procedure InsertRows(First,Last:Integer);
    procedure WaitBackup;
  public
    constructor Create(N:Integer);
    destructor Destroy; override;
    procedure Report;
    procedure Backup(const Mode:string);
    procedure CrashReady(N:Integer; Uncommitted:Boolean);
    procedure Checkpoint(const Mode:string; N:Integer);
  end;
procedure Recover;
procedure Require(B:Boolean;const Msg:string);
implementation
uses SysUtils,mormot.core.base,mormot.core.os;
const
  SourceFile='source.db';
  BackupFile='backup.db';
  CompressedFile='backup.dbsynlz';
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
procedure RequireNew(const P:string);
begin
  Require(not FileExists(P) and not DirectoryExists(P) and
    not FileExists(P+'-wal') and not FileExists(P+'-shm') and
    not FileExists(P+'-journal'),'Expected fresh path: '+P);
end;
procedure TBackupLab.InsertRows(First,Last:Integer);
begin
  FSource.Execute('WITH RECURSIVE n(i) AS (VALUES('+IntToStr(First)+
    ') UNION ALL SELECT i+1 FROM n WHERE i<'+IntToStr(Last)+
    ') INSERT INTO Sample(ID,Amount,Payload) SELECT i,(i%20001)-10000,printf(''%064d'',i) FROM n');
end;
constructor TBackupLab.Create(N:Integer);
var V:RawUtf8; I:Int64;
begin
  inherited Create;
  RequireNew(SourceFile);
  FSource:=TSqlDatabase.Create(SourceFile);
  FSource.LockingMode:=lmNormal;
  FSource.WALMode:=True;
  FSource.Synchronous:=smFull;
  FSource.UseCache:=False;
  FSource.Execute('PRAGMA wal_autocheckpoint=0');
  FSource.Execute('PRAGMA wal_autocheckpoint',I);
  Require(I=0,'Autocheckpoint enabled');
  FSource.Execute('PRAGMA journal_mode',V);
  Require((V='wal') and (FSource.Synchronous=smFull) and
    (FSource.LockingMode=lmNormal) and not FSource.UseCache,'Source settings');
  FSource.Execute('CREATE TABLE Sample(ID INTEGER PRIMARY KEY,Amount INTEGER NOT NULL,Payload TEXT NOT NULL)');
  FSource.Execute('PRAGMA wal_checkpoint(TRUNCATE)');
  // Tutti i dati attesi rimangono nel WAL fino a un checkpoint/close.
  FSource.Execute('BEGIN IMMEDIATE');
  try
    InsertRows(1,N);
    FSource.Execute('COMMIT');
  except
    FSource.Execute('ROLLBACK');
    raise;
  end;
end;
destructor TBackupLab.Destroy;
begin
  // Il worker potrebbe ancora riferirsi a self e source: fail closed.
  if (FSource<>nil) and FSource.BackupBackgroundInProcess then
    Halt(3);
  FSource.Free;
  inherited Destroy;
end;
procedure TBackupLab.Report;
var V:RawUtf8; I:Int64;
begin
  FSource.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FSource.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FSource.Execute('PRAGMA journal_mode',V); WriteLn('JOURNAL_MODE ',V);
  FSource.Execute('PRAGMA synchronous',I); WriteLn('SYNCHRONOUS ',I);
  FSource.Execute('PRAGMA wal_autocheckpoint',I); WriteLn('AUTOCHECKPOINT ',I);
end;
function TBackupLab.Progress(Sender:TSqlDatabaseBackupThread):Boolean;
begin
  Result:=True;
  case Sender.Step of
    backupSuccess: InterlockedExchange(FState,1);
    backupFailure: InterlockedExchange(FState,-1);
    backupStepOk:
      if FCrashBackup then
      begin
        // Il supervisor uccide solo questo processo. Il worker resta
        // fermo dopo un passo SQLITE_OK, prima di SQLITE_DONE.
        WriteLn('READY_BACKUP_STEP'); Flush(Output);
        ReadLn;
        Result:=False;
      end
      else if FAbort then Result:=False;
  end;
end;
procedure TBackupLab.WaitBackup;
begin
  FSource.BackupBackgroundWaitUntilFinished(30);
  // Il metodo non garantisce stop dopo timeout. Non liberare risorse vive.
  if FSource.BackupBackgroundInProcess then
    Halt(3);
end;
procedure TBackupLab.Backup(const Mode:string);
var Dest:TSqlDatabase; P:string; Step,State:Integer; Started:Boolean;
    Start,Stop:Int64; V:RawUtf8;
begin
  RequireNew(BackupFile);
  RequireNew(CompressedFile);
  Dest:=nil;
  FAbort:=Mode='abort';
  FCrashBackup:=Mode='crash-backup';
  FState:=0;
  P:=BackupFile;
  Step:=-1;
  if Mode='paged' then Step:=256;
  if FAbort or FCrashBackup then Step:=1;
  if Mode='synlz' then P:=CompressedFile;
  try
    if Mode='full' then
    begin
      Dest:=TSqlDatabase.Create(BackupFile);
      Dest.Synchronous:=smFull;
      Dest.Execute('PRAGMA journal_mode=DELETE',V);
      Require((V='delete') and (Dest.Synchronous=smFull),'Destination settings');
      WriteLn('DESTINATION_SYNC 2');
    end;
    QueryPerformanceMicroSeconds(Start);
    if Mode='offline' then
      Require(FSource.Backup(BackupFile),'Offline backup failed')
    else
    begin
      if Mode='full' then
        Started:=FSource.BackupBackgroundToDB(Dest,-1,0,Progress)
      else
        Started:=FSource.BackupBackground(P,Step,0,Progress,Mode='synlz');
      Require(Started,'Backup did not start');
      WaitBackup;
      State:=InterlockedCompareExchange(FState,0,0);
      if FAbort then Require(State=-1,'Expected terminal failure')
      else Require(State=1,'No terminal success');
    end;
    FreeAndNil(Dest);
    QueryPerformanceMicroSeconds(Stop);
    WriteLn('BACKUP_US ',Stop-Start);
    if FAbort then
    begin
      // Non affidarsi alla rimozione automatica della destinazione.
      WriteLn('ABORTED');
      Exit;
    end;
    Require(FileExists(P),'Backup artifact missing');
    if Mode='synlz' then
    begin
      Require(TSqlDatabase.IsBackupSynLZFile(P),'Invalid SynLZ artifact');
      QueryPerformanceMicroSeconds(Start);
      Require(TSqlDatabase.BackupUnSynLZ(P,BackupFile),'SynLZ restore failed');
      QueryPerformanceMicroSeconds(Stop);
      WriteLn('DECOMPRESS_US ',Stop-Start);
    end;
    WriteLn('BACKUP_OK');
  finally
    if FSource.BackupBackgroundInProcess then Halt(3);
    Dest.Free;
  end;
end;
// Misura la dimensione fisica mentre la connessione e' ancora aperta.
function BytesOnDisk(const P:string):Int64;
var R:TSearchRec;
begin
  Result:=0;
  if FindFirst(P,faAnyFile,R)=0 then
  try Result:=R.Size finally FindClose(R) end;
end;
procedure TBackupLab.Checkpoint(const Mode:string; N:Integer);
var R:TSqlRequest; Start,Stop,Busy,Frames,Done:Int64;
    Before,After,Reused:Int64;
begin
  Require((Mode='PASSIVE') or (Mode='FULL') or (Mode='RESTART') or
    (Mode='TRUNCATE'),'Invalid checkpoint');
  Before:=BytesOnDisk(SourceFile+'-wal');
  Require(Before>32,'Expected pending WAL');
  QueryPerformanceMicroSeconds(Start);
  try
    R.Prepare(FSource.DB,'PRAGMA wal_checkpoint('+RawUtf8(Mode)+')');
    Require(R.Step=SQLITE_ROW,'Checkpoint result missing');
    Busy:=R.FieldInt(0); Frames:=R.FieldInt(1); Done:=R.FieldInt(2);
    Require(R.Step=SQLITE_DONE,'Unexpected checkpoint result');
  finally R.Close end;
  QueryPerformanceMicroSeconds(Stop);
  Require((Busy=0) and (Frames>=0) and (Done=Frames),'Checkpoint incomplete');
  After:=BytesOnDisk(SourceFile+'-wal');
  if Mode='TRUNCATE' then
    Require((After=0) and (Frames=0),'TRUNCATE did not reset WAL');
  WriteLn('CHECKPOINT ',Mode,' ',Busy,' ',Frames,' ',Done,' ',Stop-Start);
  // Stessa connessione, nessuna concorrenza: osserviamo il riuso
  // fisico dopo una piccola transazione, senza inferirlo dal solo size.
  FSource.Execute('BEGIN IMMEDIATE');
  try
    InsertRows(N+1,N+256);
    FSource.Execute('COMMIT');
  except
    FSource.Execute('ROLLBACK'); raise;
  end;
  Reused:=BytesOnDisk(SourceFile+'-wal');
  WriteLn('WAL_BYTES ',Before,' ',After,' ',Reused);
  FSource.Execute('PRAGMA wal_checkpoint(TRUNCATE)');
  Require(BytesOnDisk(SourceFile+'-wal')=0,'Final truncate failed');
  WriteLn('FINAL_WAL_BYTES 0');
end;
procedure TBackupLab.CrashReady(N:Integer;Uncommitted:Boolean);
begin
  if Uncommitted then
  begin
    // Cache piccola: favorisce spill, senza affermare che sia avvenuto.
    FSource.Execute('PRAGMA cache_size=32');
    FSource.Execute('BEGIN IMMEDIATE');
    InsertRows(N+1,2*N);
    WriteLn('READY_UNCOMMITTED');
  end
  else WriteLn('READY_COMMITTED');
  Flush(Output);
  // Handshake del supervisor: stdin resta aperto fino al SIGKILL.
  ReadLn;
  raise Exception.Create('Crash supervisor did not kill child');
end;
procedure Recover;
var DB:TSqlDatabase; Start,Stop,N:Int64; V:RawUtf8;
begin
  Require(FileExists(SourceFile),'Recovery source missing');
  QueryPerformanceMicroSeconds(Start);
  DB:=TSqlDatabase.Create(SourceFile,'',SQLITE_OPEN_READWRITE);
  try
    DB.Execute('SELECT count(*) FROM Sample',N);
    QueryPerformanceMicroSeconds(Stop);
    WriteLn('RECOVER_US ',Stop-Start);
    WriteLn('COUNT ',N);
    DB.Execute('PRAGMA integrity_check',V);
    Require(V='ok','Integrity check failed');
  finally DB.Free end;
end;
end.
