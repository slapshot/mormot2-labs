program Lab38ResidentBom;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,
  lab.bom.domain,lab.bom.repository,lab.bom.scope,lab.bom.sqlite;
const DbPath='bom.db';
type
  // Fault adapter: simula perdita di risposta al chiamante DOPO un commit
  // reale. Non simula un crash fisico o un problema SQLite.
  TUncertainStore=class(TInterfacedObject,IMonitorStore)
  private FInner:IMonitorStore;
  public
    constructor Create(const Inner:IMonitorStore);
    function Load(ID:Int64):TMonitorSnapshot;
    function Commit(const Changes:TMonitorChanges):TCommitOutcome;
  end;
constructor TUncertainStore.Create(const Inner:IMonitorStore);
begin inherited Create; FInner:=Inner end;
function TUncertainStore.Load(ID:Int64):TMonitorSnapshot;
begin Result:=FInner.Load(ID) end;
function TUncertainStore.Commit(const Changes:TMonitorChanges):TCommitOutcome;
begin
  Result:=FInner.Commit(Changes);
  Require(Result=coCommitted,'Expected durable fixture commit');
  raise Exception.Create('Injected lost acknowledgement');
end;
procedure Check(const D:TMonitorSnapshot; ID,Rev:Int64; Health:TMonitorHealth);
begin Require((D.ID=ID) and (D.Revision=Rev) and (D.Health=Health),'Snapshot mismatch') end;
procedure RunResidentScenario(const Mode,Path:string; Test:TSynTestCase);
var R,R2:IMonitorStore; A,B:TMonitorScope; D:TMonitorSnapshot;
    Rejected:Boolean; I:Integer; T0,T1:Int64; H:TMonitorHealth;
  procedure Verify(Condition:Boolean;const Msg:string);
  begin
    if Test<>nil then Test.Check(Condition,Msg);
    if not Condition then raise Exception.Create(Msg);
  end;
  procedure VerifySnapshot(const Snap:TMonitorSnapshot; ID,Rev:Int64; Health:TMonitorHealth);
  begin Verify((Snap.ID=ID) and (Snap.Revision=Rev) and (Snap.Health=Health),'Snapshot mismatch') end;
begin
  R:=TSqliteMonitorStore.Create(Path,True,Mode='rollback');
  if Mode='uncertain' then R:=TUncertainStore.Create(R);
  A:=TMonitorScope.Create(R,2); B:=nil;
  try
    VerifySnapshot(A.Read(1),1,0,mhUnknown);
    Verify(A.SameResident(1),'Identity mismatch');
    if Mode='conflict' then
    begin
      // Due connessioni e due scope con snapshot della stessa revisione.
      // Interleaving deterministico, non benchmark multi-thread.
      R2:=TSqliteMonitorStore.Create(Path,False,False);
      B:=TMonitorScope.Create(R2,2);
      VerifySnapshot(B.Read(1),1,0,mhUnknown);
      VerifySnapshot(B.Read(2),2,0,mhUnknown);
      A.Stage(1,mhAlive);
      Verify(A.Commit=coCommitted,'First writer failed');
      B.Stage(1,mhOffline); B.Stage(2,mhOffline);
      // Lo scope riempie gli slot dal fondo: ID2 e' elaborato prima di ID1.
      // ID2 viene scritto, poi il CAS stale su ID1 impone rollback.
      Verify(B.Commit=coConflict,'Stale commit accepted');
      Verify(B.DirtyCount=0,'Staging survived conflict');
      VerifySnapshot(B.Read(2),2,0,mhUnknown); VerifySnapshot(B.Read(1),1,1,mhAlive);
    end
    else if Mode='workload' then
    begin
      VerifySnapshot(A.Read(2),2,0,mhUnknown);
      QueryPerformanceMicroSeconds(T0);
      for I:=1 to 30 do
      begin
        if Odd(I) then H:=mhAlive else H:=mhOffline;
        A.Stage(1,H); A.Stage(2,H);
        Verify(A.Commit=coCommitted,'Workload commit failed');
      end;
      QueryPerformanceMicroSeconds(T1);
      VerifySnapshot(A.Read(1),1,30,mhOffline); VerifySnapshot(A.Read(2),2,30,mhOffline);
      WriteLn('COMMIT_US ',T1-T0);
    end
    else
    begin
      // Prima snapshot per valore; il chiamante non puo' mutare il BOM.
      D:=A.Read(1); D.Health:=mhOffline;
      VerifySnapshot(A.Read(1),1,0,mhUnknown);
      Rejected:=False;
      try A.Stage(1,mhUnknown) except on E:Exception do
        begin Verify(E.Message='Invalid evaluation','Wrong validation'); Rejected:=True end end;
      Verify(Rejected and (A.DirtyCount=0),'Invalid evaluation accepted');
      A.Stage(1,mhAlive); A.Stage(2,mhOffline);
      Verify(A.DirtyCount=2,'Dirty count');
      VerifySnapshot(A.Read(1),1,0,mhUnknown);
      Rejected:=False;
      try A.Evict(1) except on E:Exception do
        begin Verify(E.Message='Dirty eviction blocked','Wrong eviction error'); Rejected:=True end end;
      Verify(Rejected,'Dirty eviction permitted');
      Rejected:=False;
      try D:=A.Read(3) except on E:Exception do
        begin Verify(E.Message='Scope capacity reached','Wrong capacity error'); Rejected:=True end end;
      Verify(Rejected,'Capacity exceeded');
      if Mode='uncertain' then
      begin
        Rejected:=False;
        try A.Commit except on E:Exception do
          begin Verify(E.Message='Injected lost acknowledgement','Wrong failure'); Rejected:=True end end;
        Verify(Rejected,'Uncertain commit not propagated');
        Rejected:=False;
        try D:=A.Read(1) except on E:Exception do
          begin Verify(E.Message='Scope invalidated by uncertain commit','Wrong poison error'); Rejected:=True end end;
        Verify(Rejected,'Poisoned scope reused');
      end
      else if Mode='rollback' then
      begin
        Verify(A.Commit=coRolledBack,'Rollback not reported');
        Verify(A.DirtyCount=0,'Rollback left dirty changes');
        VerifySnapshot(A.Read(1),1,0,mhUnknown); VerifySnapshot(A.Read(2),2,0,mhUnknown);
      end
      else
      begin
        A.Abort; Verify(A.DirtyCount=0,'Abort left dirty changes');
        Verify(A.Commit=coCommitted,'Empty commit failed');
        A.Stage(1,mhAlive); A.Stage(2,mhOffline);
        Verify(A.Commit=coCommitted,'Commit failed');
        Verify(A.DirtyCount=0,'Commit left dirty changes');
        VerifySnapshot(A.Read(1),1,1,mhAlive); VerifySnapshot(A.Read(2),2,1,mhOffline);
        A.Stage(1,mhAlive); Verify(A.DirtyCount=0,'No-op dirty');
        A.Evict(1); VerifySnapshot(A.Read(3),3,0,mhUnknown); A.Evict(3);
        VerifySnapshot(A.Read(1),1,1,mhAlive);
      end;
    end;
  finally B.Free; A.Free; R2:=nil; R:=nil end;
  WriteLn('PASS Lab 38 ',Mode);
end;
type
  TResidentTests=class(TSynTestCase)
  private
    procedure Scenario(const Mode:string);
  published
    procedure Commit;
    procedure Rollback;
    procedure Conflict;
    procedure Uncertain;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Resident;
  end;
procedure TResidentTests.Scenario(const Mode:string);
var Tmp:TLabTempDb;
begin
  Tmp:=TLabTempDb.Create;
  try RunResidentScenario(Mode,Tmp.Path,Self); Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TResidentTests.Commit;
begin Scenario('commit') end;
procedure TResidentTests.Rollback;
begin Scenario('rollback') end;
procedure TResidentTests.Conflict;
begin Scenario('conflict') end;
procedure TResidentTests.Uncertain;
begin Scenario('uncertain') end;
procedure TLabSuite.Resident;
begin AddCase(TResidentTests) end;
var Mode:string;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 38 - resident aggregate'); Exit end;
  if ParamCount<>1 then Halt(2);
  Mode:=ParamStr(1);
  if (Mode<>'commit') and (Mode<>'rollback') and (Mode<>'conflict') and
     (Mode<>'uncertain') and (Mode<>'workload') then Halt(2);
  RunResidentScenario(Mode,DbPath,nil);
end.
