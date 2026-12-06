program Lab24BPersistentObjects;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,
  lab.objects.domain,lab.objects.contracts,
  lab.objects.cache,lab.objects.sqlite;
const DbPath='objects.db';
procedure MemorySnapshot(const Tag:string);
var F:TextFile; S,V:string; RSS,HWM:Int64;
begin
  RSS:=-1; HWM:=-1;
  AssignFile(F,'/proc/self/status'); Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F,S);
      if (Copy(S,1,6)='VmRSS:') or (Copy(S,1,6)='VmHWM:') then
      begin
        V:=Trim(Copy(S,7,Length(S)));
        Require(Copy(V,Length(V)-1,2)='kB','Unexpected proc unit');
        V:=Trim(Copy(V,1,Length(V)-2));
        if Copy(S,1,6)='VmRSS:' then RSS:=StrToInt64(V)
        else HWM:=StrToInt64(V);
      end;
    end;
  finally CloseFile(F) end;
  Require((RSS>=0) and (HWM>=0),'Missing proc metrics');
  WriteLn(Tag,' ',RSS,' ',HWM);
end;
procedure CheckData(const D:TItemData;ID:Integer;var Sum:Int64);
begin
  Require((D.ID=ID) and (D.Amount=ExpectedAmount(ID)) and
    (D.Payload=ExpectedPayload(ID)),'Data mismatch');
  Inc(Sum,D.ID);
end;
procedure RunReads(const Repo:IItemRepository;const Mode:string;N:Integer);
var C:TIdentityMap; First,Count,I,Pass,Capacity,Peak,Hits,Misses,Ranges,Evictions:Integer;
    Started,Stopped,Sum:Int64;
begin
  C:=nil; Sum:=0; Peak:=0; Hits:=0; Misses:=0; Ranges:=0; Evictions:=0;
  MemorySnapshot('MEMORY_BEFORE');
  QueryPerformanceMicroSeconds(Started);
  if Mode='point' then
  begin
    for I:=1 to N do
      for Pass:=1 to 2 do
      begin CheckData(Repo.Load(I),I,Sum); Inc(Misses) end;
  end
  else
  begin
    Capacity:=N;
    if (Mode='window') and (N>4096) then Capacity:=4096;
    C:=TIdentityMap.Create(Repo,Capacity);
    try
      First:=1;
      while First<=N do
      begin
        Count:=N-First+1;
        if Count>Capacity then Count:=Capacity;
        if (Mode='paged-retained') and (Count>4096) then Count:=4096;
        C.Preload(First,Count);
        if Mode='retained-trace' then MemorySnapshot('PHASE_AFTER_INSTALL');
        if Mode<>'paged-retained' then
          for Pass:=1 to 2 do
            for I:=First to First+Count-1 do CheckData(C.Read(I),I,Sum);
        Inc(First,Count);
      end;
      if Mode='paged-retained' then
      begin
        MemorySnapshot('PHASE_AFTER_INSTALL');
        for Pass:=1 to 2 do
          for I:=1 to N do CheckData(C.Read(I),I,Sum);
      end;
      if Mode='retained-trace' then MemorySnapshot('PHASE_AFTER_READS');
      Peak:=C.Peak; Hits:=C.Hits; Misses:=C.Misses;
      Ranges:=C.Ranges; Evictions:=C.Evictions;
    finally C.Free end;
  end;
  QueryPerformanceMicroSeconds(Stopped);
  WriteLn('MODE ',Mode);
  WriteLn('ELAPSED_US ',Stopped-Started);
  WriteLn('CHECKSUM ',Sum);
  WriteLn('PEAK_OBJECTS ',Peak);
  WriteLn('HITS ',Hits); WriteLn('MISSES ',Misses);
  WriteLn('RANGES ',Ranges); WriteLn('EVICTIONS ',Evictions);
  MemorySnapshot('MEMORY_AFTER');
end;
procedure SelfTest(const Path:string; Test:TSynTestCase);
var Adapter:TSqliteItemRepository; Repo:IItemRepository; C:TIdentityMap;
    D:TItemData; Rejected:Boolean;
  procedure Verify(Condition:Boolean;const Msg:string);
  begin
    if Test<>nil then Test.Check(Condition,Msg);
    if not Condition then raise Exception.Create(Msg);
  end;
begin
  Adapter:=TSqliteItemRepository.Create(Path,16,False);
  Repo:=Adapter;
  C:=TIdentityMap.Create(Repo,4);
  try
    C.Preload(1,4);
    Verify(C.SameResident(1),'Identity mismatch');
    C.SetAmount(1,12345); C.SetAmount(2,23456);
    C.SetAmount(3,ExpectedAmount(3));
    Verify(C.DirtyCount=2,'Dirty tracking mismatch');
    C.Preload(1,4);
    D:=C.Read(1); Verify(D.Amount=12345,'Preload lost dirty value');
    Rejected:=False;
    try D:=C.Read(5) except on E:Exception do
      begin Verify(E.Message='Dirty eviction blocked','Unexpected error'); Rejected:=True end end;
    Verify(Rejected,'Dirty eviction permitted');
    Rejected:=False;
    try C.Preload(5,4) except on E:Exception do
      begin Verify(E.Message='Dirty eviction blocked','Unexpected error'); Rejected:=True end end;
    Verify(Rejected and (C.DirtyCount=2),'Dirty range eviction permitted');
    D:=Repo.Load(1); Verify(D.Amount=ExpectedAmount(1),'Implicit write');
    Adapter.InjectRollback;
    Rejected:=False;
    try C.Flush except on E:Exception do
      begin Verify(E.Message='Injected pre-commit rollback','Unexpected rollback error'); Rejected:=True end end;
    Verify(Rejected and (C.DirtyCount=2),'Dirty lost on rollback');
    D:=Repo.Load(1); Verify(D.Amount=ExpectedAmount(1),'Rollback row 1');
    D:=Repo.Load(2); Verify(D.Amount=ExpectedAmount(2),'Rollback row 2');
    C.Flush;
    Verify(C.DirtyCount=0,'Clean after commit');
    C.Preload(5,4);
    Verify((C.Peak=4) and (C.Evictions=4),'Bound/eviction mismatch');
    D:=C.Read(1); Verify(D.Amount=12345,'Reload lost commit');
    C.SetAmount(3,34567); // intentionally unflushed
  finally C.Free; Repo:=nil end;
  Repo:=TSqliteItemRepository.Create(Path,0,True);
  D:=Repo.Load(1); Verify(D.Amount=12345,'Restart row 1');
  D:=Repo.Load(2); Verify(D.Amount=23456,'Restart row 2');
  D:=Repo.Load(3); Verify(D.Amount=ExpectedAmount(3),'Destructor wrote dirty data');
  Repo:=nil;
  WriteLn('IDENTITY_ROLLBACK_RESTART_OK');
end;
type
  TObjectsTests=class(TSynTestCase)
  published
    procedure IdentityRollbackRestart;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Objects;
  end;
procedure TObjectsTests.IdentityRollbackRestart;
var Tmp:TLabTempDb;
begin
  Tmp:=TLabTempDb.Create;
  try SelfTest(Tmp.Path,Self); Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Objects;
begin AddCase(TObjectsTests) end;
function Run:Integer;
var Mode:string; N:Integer; Adapter:TSqliteItemRepository; Repo:IItemRepository;
begin
  Result:=2;
  if ParamCount<>2 then Exit;
  Mode:=ParamStr(1);
  if not TryStrToInt(ParamStr(2),N) or (N<1) or (N>500000) then Exit;
  if (Mode<>'seed') and (Mode<>'point') and (Mode<>'retained') and
    (Mode<>'window') and (Mode<>'selftest') and (Mode<>'retained-trace') and
    (Mode<>'paged-retained') and (Mode<>'json-probe') then Exit;
  try
    if Mode='selftest' then SelfTest(DbPath,nil)
    else
    begin
      if Mode='seed' then Adapter:=TSqliteItemRepository.Create(DbPath,N,False)
      else Adapter:=TSqliteItemRepository.Create(DbPath,0,True);
      Repo:=Adapter;
      try
        Adapter.Report;
        if Mode='seed' then WriteLn('SEEDED ',N)
        else if Mode='json-probe' then Adapter.ProbeJson(N,MemorySnapshot)
        else
        begin
          if Mode='retained-trace' then Adapter.OnSnapshot:=MemorySnapshot;
          RunReads(Repo,Mode,N);
        end;
      finally Repo:=nil end;
    end;
    WriteLn('PASS Lab 24B'); Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 24B - persistent objects')
  else ExitCode:=Run;
end.
