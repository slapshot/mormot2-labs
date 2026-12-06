unit lab.backup.orm;
{$mode delphi}{$H+}
interface
// Fixture ORM reale e restore senza migrazioni implicite.
procedure OrmSeed(N:Integer);
procedure OrmRestore(N:Integer);
implementation
uses SysUtils,mormot.core.base,mormot.orm.core,mormot.rest.sqlite3,
  mormot.db.raw.sqlite3,lab.backup.store;
type
  TOrmSample=class(TOrmCaseSensitive)
  private
    FAmount:Int64;
    FPayload:RawUtf8;
  published
    property Amount:Int64 read FAmount write FAmount;
    property Payload:RawUtf8 read FPayload write FPayload;
  end;
function Payload(I:Integer):RawUtf8;
var S:string;
begin
  S:=IntToStr(I);
  Result:=RawUtf8(StringOfChar('0',64-Length(S))+S);
end;
procedure Fresh(const P:string);
begin
  Require(not FileExists(P) and not DirectoryExists(P) and
    not FileExists(P+'-wal') and not FileExists(P+'-shm') and
    not FileExists(P+'-journal'),'Expected fresh path');
end;
procedure OrmSeed(N:Integer);
var S:TRestServerDB; Row:TOrmSample; D:TSqlDatabase;
    B:TSqlite3Backup; I,StepCode,FinishCode:Integer;
begin
  Fresh('source.db'); Fresh('backup.db');
  S:=TRestServerDB.CreateWithOwnModel([TOrmSample],'source.db',False);
  Row:=nil; D:=nil;
  try
    S.DB.LockingMode:=lmNormal;
    S.DB.WALMode:=True;
    S.DB.Synchronous:=smFull;
    S.DB.UseCache:=False;
    S.DB.Execute('PRAGMA wal_autocheckpoint=0');
    Require(S.DB.WALMode and (S.DB.Synchronous=smFull),'Source settings');
    S.Server.CreateMissingTables;
    Row:=TOrmSample.Create;
    Require(S.Orm.TransactionBegin(TOrmSample),'ORM begin failed');
    try
      for I:=1 to N do
      begin
        Row.IDValue:=0;
        Row.Amount:=(I mod 20001)-10000;
        Row.Payload:=Payload(I);
        Require(S.Orm.Add(Row,True)=I,'ORM Add failed');
      end;
      S.Orm.Commit(1,True);
      Require(not S.DB.TransactionActive,'Commit incomplete');
    except S.Orm.RollBack; raise end;
    // API nativa a basso livello: a differenza del wrapper asincrono
    // controlliamo sia SQLITE_DONE sia il risultato di backup_finish.
    D:=TSqlDatabase.Create('backup.db');
    D.Synchronous:=smFull;
    D.Execute('PRAGMA journal_mode=DELETE');
    B:=sqlite3.backup_init(D.DB,'main',S.DB.DB,'main');
    Require(B<>0,'backup_init failed');
    try StepCode:=sqlite3.backup_step(B,-1);
    finally FinishCode:=sqlite3.backup_finish(B) end;
    Require((StepCode=SQLITE_DONE) and (FinishCode=SQLITE_OK),'Backup failed');
    WriteLn('ORM_SEED_OK ',N);
  finally D.Free; Row.Free; S.Free end;
end;
procedure OrmRestore(N:Integer);
var S:TRestServerDB; Row:TOrmSample; I:Integer;
begin
  Require(FileExists('source.db'),'Missing restored file');
  S:=TRestServerDB.CreateWithOwnModel([TOrmSample],'source.db',False);
  Row:=nil;
  try
    // Non chiamare CreateMissingTables: una fixture incompleta deve fallire.
    S.DB.UseCache:=False;
    Row:=TOrmSample.Create;
    for I:=1 to N do
    begin
      Require(S.Orm.Retrieve(I,Row),'ORM Retrieve failed');
      Require((Row.ID=I) and (Row.Amount=(I mod 20001)-10000) and
        (Row.Payload=Payload(I)),'Restored ORM value mismatch');
    end;
    WriteLn('ORM_RESTORE_OK ',N);
  finally Row.Free; S.Free end;
end;
end.
