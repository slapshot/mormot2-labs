program Lab40Hardening;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,BaseUnix,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.base,mormot.core.os,
  mormot.db.raw.sqlite3,mormot.db.raw.sqlite3.static;
type
  TAdmission=(adAccepted,adReplay,adConflict,adDenied,adInvalid,adDraining);
  TFault=(ftNone,ftBeforeCommit,ftAfterCommit);
  // Single-owner, single-thread fixture. Producer is trusted auth context,
  // NOT a client-provided identity. No HTTP/authentication in this lab.
  TIngestStore=class
  private
    FDb:TSqlDataBase;
    FDraining:Boolean;
    function Scalar(const SQL:RawUtf8):Int64;
  public
    constructor Create(Seed:Boolean;const Path:string='ingest.db');
    destructor Destroy;override;
    procedure Drain;
    procedure Revoke(Producer:Int64);
    function Admit(Producer,EventID,Asset,Value:Int64;Fault:TFault=ftNone):TAdmission;
  end;
procedure Require(B:Boolean;const Msg:string);
begin if not B then raise Exception.Create(Msg) end;
function Num(V:Int64):RawUtf8;
begin Result:=RawUtf8(IntToStr(V)) end;
procedure Crash(const Marker:string);
begin
  WriteLn(Marker); Flush(Output);
  fpKill(fpGetPid,SIGKILL);
  raise Exception.Create('SIGKILL failed');
end;
constructor TIngestStore.Create(Seed:Boolean;const Path:string);
var Mode:RawUtf8;
begin
  inherited Create;
  if Seed then
    Require(not FileExists(Path) and not FileExists(Path+'-journal') and
      not FileExists(Path+'-wal') and not FileExists(Path+'-shm'),'Expected fresh fixture')
  else Require(FileExists(Path),'Missing fixture');
  FDb:=TSqlDataBase.Create(Path);
  FDb.LockingMode:=lmNormal;
  FDb.WALMode:=False;
  FDb.Synchronous:=smFull;
  FDb.UseCache:=False;
  FDb.Execute('PRAGMA foreign_keys=ON');
  FDb.Execute('PRAGMA journal_mode',Mode);
  Require((Mode='delete') and (Scalar('PRAGMA synchronous')=2) and
    (Scalar('PRAGMA foreign_keys')=1),'Unexpected database settings');
  if Seed then
  begin
    FDb.Execute('CREATE TABLE grant_scope(producer INTEGER PRIMARY KEY,asset INTEGER NOT NULL,enabled INTEGER NOT NULL CHECK(enabled IN (0,1)))');
    FDb.Execute('INSERT INTO grant_scope VALUES (1,10,1),(2,20,1)');
    FDb.Execute('CREATE TABLE observation(producer INTEGER NOT NULL,event_id INTEGER NOT NULL,asset INTEGER NOT NULL,value INTEGER NOT NULL,PRIMARY KEY(producer,event_id))');
    FDb.Execute('CREATE TABLE pending(producer INTEGER NOT NULL,event_id INTEGER NOT NULL,PRIMARY KEY(producer,event_id),FOREIGN KEY(producer,event_id) REFERENCES observation(producer,event_id))');
    FDb.Execute('CREATE TABLE evaluation_work(asset INTEGER PRIMARY KEY,generation INTEGER NOT NULL CHECK(generation>=0))');
    FDb.Execute('INSERT INTO evaluation_work VALUES (10,0),(20,0)');
  end;
end;
destructor TIngestStore.Destroy;
begin FDb.Free; inherited Destroy end;
function TIngestStore.Scalar(const SQL:RawUtf8):Int64;
begin FDb.Execute(SQL,Result) end;
procedure TIngestStore.Drain;
begin FDraining:=True end;
procedure TIngestStore.Revoke(Producer:Int64);
begin FDb.Execute('UPDATE grant_scope SET enabled=0 WHERE producer='+Num(Producer)) end;
function TIngestStore.Admit(Producer,EventID,Asset,Value:Int64;Fault:TFault):TAdmission;
var Key:RawUtf8;
begin
  if FDraining then begin Result:=adDraining; Exit end;
  if (Producer<=0) or (EventID<=0) or (Asset<=0) or (Value<0) or (Value>100) then
    begin Result:=adInvalid; Exit end;
  Require(not FDb.TransactionActive,'Unexpected active transaction');
  Key:='producer='+Num(Producer)+' AND event_id='+Num(EventID);
  FDb.TransactionBegin(tbImmediate);
  try
    Require(FDb.TransactionActive,'Begin failed');
    // Check current server-owned scope BEFORE dedup; revocation is not cached.
    if Scalar('SELECT count(*) FROM grant_scope WHERE producer='+Num(Producer)+
      ' AND asset='+Num(Asset)+' AND enabled=1')<>1 then
      begin FDb.RollBack; Result:=adDenied; Exit end;
    if Scalar('SELECT count(*) FROM observation WHERE '+Key)=1 then
    begin
      if Scalar('SELECT count(*) FROM observation WHERE '+Key+' AND asset='+Num(Asset)+
        ' AND value='+Num(Value))=1 then Result:=adReplay
      else Result:=adConflict;
      FDb.RollBack; Exit;
    end;
    FDb.Execute('INSERT INTO observation VALUES ('+Num(Producer)+','+Num(EventID)+
      ','+Num(Asset)+','+Num(Value)+')');
    FDb.Execute('INSERT INTO pending VALUES ('+Num(Producer)+','+Num(EventID)+')');
    FDb.Execute('UPDATE evaluation_work SET generation=generation+1 WHERE asset='+Num(Asset));
    Require(Scalar('SELECT changes()')=1,'Missing work row');
    if Fault=ftBeforeCommit then Crash('CRASH_BEFORE_COMMIT');
    FDb.Commit;
    Require(not FDb.TransactionActive,'Commit incomplete');
    if Fault=ftAfterCommit then Crash('CRASH_AFTER_COMMIT');
    Result:=adAccepted;
  except
    if FDb.TransactionActive then FDb.RollBack;
    raise;
  end;
end;
procedure Run(const Mode:string);
var S:TIngestStore; I:Integer; T0,T1,T2:Int64;
begin
  S:=TIngestStore.Create(Mode='seed');
  try
    if Mode='policy' then
    begin
      Require(S.Admit(1,1,10,42)=adAccepted,'Accept');
      Require(S.Admit(1,1,10,42)=adReplay,'Replay');
      Require(S.Admit(1,1,10,43)=adConflict,'Changed payload');
      Require(S.Admit(1,1,20,42)=adDenied,'Cross asset');
      Require(S.Admit(99,1,10,42)=adDenied,'Unknown producer');
      Require(S.Admit(2,1,20,42)=adAccepted,'Producer scoped key');
      Require(S.Admit(1,2,10,101)=adInvalid,'Invalid value');
      Require(S.Admit(1,0,10,42)=adInvalid,'Invalid event');
      S.Revoke(1);
      Require(S.Admit(1,1,10,42)=adDenied,'Revoked replay');
      Require(S.Admit(1,2,10,42)=adDenied,'Revoked new event');
      S.Drain;
      Require(S.Admit(2,2,20,42)=adDraining,'Admission during drain');
    end
    else if Mode='crash-before' then S.Admit(1,1,10,42,ftBeforeCommit)
    else if Mode='crash-after' then S.Admit(1,1,10,42,ftAfterCommit)
    else if Mode='recover-before' then
      Require(S.Admit(1,1,10,42)=adAccepted,'Uncommitted event survived')
    else if Mode='recover-after' then
      Require(S.Admit(1,1,10,42)=adReplay,'Committed event lost')
    else if Mode='workload' then
    begin
      QueryPerformanceMicroSeconds(T0);
      for I:=1 to 200 do Require(S.Admit(1,I,10,I mod 101)=adAccepted,'Workload insert');
      QueryPerformanceMicroSeconds(T1);
      for I:=1 to 200 do Require(S.Admit(1,I,10,I mod 101)=adReplay,'Workload replay');
      QueryPerformanceMicroSeconds(T2);
      WriteLn('ACCEPT_US ',T1-T0);
      WriteLn('REPLAY_US ',T2-T1);
    end;
  finally S.Free end;
  WriteLn('PASS Lab 40 ',Mode);
end;
type
  TAdmissionTests=class(TSynTestCase)
  published
    procedure Policy;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Admission;
  end;
procedure TAdmissionTests.Policy;
var Tmp:TLabTempDb; S:TIngestStore;
begin
  Tmp:=TLabTempDb.Create;
  try
    S:=TIngestStore.Create(True,Tmp.Path);
    try
      Check(S.Admit(1,1,10,42)=adAccepted,'Accept');
      Check(S.Admit(1,1,10,42)=adReplay,'Replay');
      Check(S.Admit(1,1,10,43)=adConflict,'Conflict');
      Check(S.Admit(1,1,20,42)=adDenied,'Cross asset');
      Check(S.Admit(99,1,10,42)=adDenied,'Unknown producer');
      Check(S.Admit(2,1,20,42)=adAccepted,'Producer scoped key');
      Check(S.Admit(1,2,10,101)=adInvalid,'Invalid value');
      Check(S.Admit(1,0,10,42)=adInvalid,'Invalid event');
      S.Revoke(1);
      Check(S.Admit(1,1,10,42)=adDenied,'Revoked replay');
      Check(S.Admit(1,2,10,42)=adDenied,'Revoked new event');
      S.Drain; Check(S.Admit(2,2,20,42)=adDraining,'Draining');
    finally S.Free end;
    Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Admission;
begin AddCase(TAdmissionTests) end;
var Mode:string;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 40 - admission'); Exit end;
  if ParamCount<>1 then Halt(2);
  Mode:=ParamStr(1);
  if (Mode<>'seed') and (Mode<>'policy') and (Mode<>'crash-before') and
     (Mode<>'crash-after') and (Mode<>'recover-before') and
     (Mode<>'recover-after') and (Mode<>'workload') then Halt(2);
  Run(Mode);
end.
