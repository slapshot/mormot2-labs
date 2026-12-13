program Lab24MemoryAllocators;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.os,mormot.core.test,lab.native.runner,lab.memory.workload;
type
  TMemoryTests = class(TSynTestCase)
  published
    procedure RawParity;
    procedure BoundedObjects;
    procedure CrossThreadOwnership;
    procedure FixedLiveChurn;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Memory;
  end;
procedure TMemoryTests.RawParity;
const N=1024;
var A,B:TMemoryResult;
begin
  A:=RawWorkload(N,1);
  Check(A.Checksum=QWord(N)*(N+1),'Expected checksum');
  Check(A.Allocations=N+N div 2,'Refill count');
  Check(A.Releases=A.Allocations,'Raw blocks drained');
  B:=RawWorkload(N,2);
  Check(B.Checksum=A.Checksum,'Two-participant checksum');
  Check((B.Allocations=A.Allocations) and (B.Releases=B.Allocations),'Two-participant accounting');
  B:=RawWorkload(N,4);
  Check(B.Checksum=A.Checksum,'Four-participant checksum');
  Check((B.Allocations=A.Allocations) and (B.Releases=B.Allocations),'Four-participant accounting');
  B:=RawWorkload(N+1,4);
  CheckEqual(B.Checksum,QWord(N+1)*(N+2),'Uneven partitions');
  Check((B.Allocations=N+1+(N+1) div 2) and (B.Releases=B.Allocations),'Uneven refill accounting');
end;
procedure TMemoryTests.BoundedObjects;
const N=1025;
var A:TMemoryResult;
begin
  A:=ObjectWorkload(N,63);
  Check(A.Checksum=QWord(N)*(N+1) div 2,'Expected checksum');
  Check(A.Allocations=N,'Allocation count');
  Check(A.PeakObjects=63,'Bounded lifetime');
  Check((A.Releases=N) and (A.LiveObjects=0),'Objects drained');
  A:=ObjectWorkload(N,N);
  Check((A.PeakObjects=N) and (A.LiveObjects=0),'Retained set drained');
  Check((A.Checksum=QWord(N)*(N+1) div 2) and (A.Allocations=N) and
    (A.Releases=N),'Retained accounting');
  A:=ObjectWorkload(N,1);
  Check((A.PeakObjects=1) and (A.LiveObjects=0),'Single-slot window drained');
  Check((A.Checksum=QWord(N)*(N+1) div 2) and (A.Allocations=N) and
    (A.Releases=N),'Single-slot accounting');
end;

procedure TMemoryTests.CrossThreadOwnership;
const
  N = 1025;
  Capacity = 17;
var
  R: TMemoryResult;
begin
  R := TransferWorkload(N, Capacity);
  CheckEqual(R.Checksum, QWord(N) * (N + 1) div 2, 'Consumer saw all payloads in sequence');
  Check((R.Allocations = N) and (R.Releases = N), 'Cross-thread raw frees');
  CheckEqual(R.Transfers, N, 'Transferred raw block, string and interface');
  CheckEqual(R.PeakObjects, Capacity, 'Bounded batch including partial tail');
  CheckEqual(R.Destroyed, N, 'Final interface releases');
  CheckEqual(R.WrongThread, 0, 'All destructors ran on the consumer');
  CheckEqual(R.LiveObjects, 0, 'No live interface objects after join');
end;

var
  NativeChurnSample: TMemoryResult;

procedure CaptureChurnSample(const Snapshot: TMemoryResult);
begin
  NativeChurnSample := Snapshot;
end;

procedure TMemoryTests.FixedLiveChurn;
const
  Count = 127;
var
  R: TMemoryResult;
begin
  NativeChurnSample := Default(TMemoryResult);
  R := ChurnWorkload(Count, 0, CaptureChurnSample, 3);
  CheckEqual(R.Cycles, 3, 'Deterministic multiple cycles');
  CheckEqual(NativeChurnSample.LiveBlocks, Count, 'Active fixed live set');
  Check(NativeChurnSample.LiveBytes > 0, 'Active payload bytes');
  CheckEqual(NativeChurnSample.Allocations - NativeChurnSample.Releases, QWord(Count),
    'Only the current set is outstanding');
  CheckEqual(R.Checksum, QWord(3 * Count) * (Count + 1) div 2, 'Validated fixed set');
  Check((R.Allocations = 4 * Count) and (R.Releases = R.Allocations), 'Churn allocation accounting');
  Check((R.LiveBlocks = 0) and (R.LiveBytes = 0), 'Churn drained');
end;

procedure TLabSuite.Memory;
begin AddCase(TMemoryTests) end;
function Allocator:string;
begin
  {$ifdef FPC_X64MM}
    {$ifdef FPCMM_BOOST}
    Result:='boost';
    {$else}
    Result:='server';
    {$endif}
  {$else}
    {$ifdef FPC_LIBCMM}
    Result:='libc';
    {$else}
    Result:='rtl';
    {$endif}
  {$endif}
end;
procedure MemorySnapshot(const Tag:string);
var F:TextFile; S,V:string; RSS,HWM:Int64;
begin
  RSS:=-1; HWM:=-1;
  AssignFile(F,'/proc/self/status');
  Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F,S);
      if (Copy(S,1,6)='VmRSS:') or (Copy(S,1,6)='VmHWM:') then
      begin
        V:=Trim(Copy(S,7,Length(S)));
        if Copy(V,Length(V)-1,2)<>'kB' then
          raise Exception.Create('Unexpected proc unit');
        V:=Trim(Copy(V,1,Length(V)-2));
        if Copy(S,1,6)='VmRSS:' then RSS:=StrToInt64(V)
        else HWM:=StrToInt64(V);
      end;
    end;
  finally CloseFile(F) end;
  if (RSS<0) or (HWM<0) then raise Exception.Create('Missing proc metrics');
  WriteLn(Tag,' ',RSS,' ',HWM);
end;

procedure RuntimeManager;
var
  MM: TMemoryManager;
begin
  GetMemoryManager(MM);
  WriteLn('MANAGER ', HexStr(PtrUInt(@MM.GetMem), SizeOf(Pointer) * 2),
    ' ', HexStr(PtrUInt(@MM.FreeMem), SizeOf(Pointer) * 2));
  {$ifdef FPC_X64MM}
  WriteLn('NATIVE_FLAGS ', Trim(FPCMM_FLAGS));
  {$endif}
end;

procedure HeapSample(const Tag: string);
var
  Heap: TFPCHeapStatus;
begin
  Heap := System.GetFPCHeapStatus;
  WriteLn('HEAP_', Tag, ' ', Heap.CurrHeapSize, ' ', Heap.CurrHeapUsed, ' ', Heap.MaxHeapSize);
  {$ifdef FPC_X64MM}
  WriteLn('NATIVE_HEAP_', Tag, ' ',
    mormot.core.fpcx64mm.GetHeapStatus('', 4, 4, False, True));
  {$endif}
end;

procedure ChurnSample(const Snapshot: TMemoryResult);
begin
  WriteLn('ACTIVE ', Snapshot.Cycles, ' ', Snapshot.LiveBlocks, ' ', Snapshot.LiveBytes,
    ' ', Snapshot.Allocations, ' ', Snapshot.Releases, ' ', Snapshot.Checksum);
  HeapSample('ACTIVE');
  Flush(Output);
end;

procedure SynchronizeMeasurement(const Tag: string);
var
  Ack: string;
begin
  HeapSample(Tag);
  WriteLn('SYNC ', Tag);
  Flush(Output);
  ReadLn(Ack);
  if Ack <> Tag then
    raise Exception.Create('Invalid measurement acknowledgement');
end;

{$ifdef FPCMM_REPORTMEMORYLEAKS}
var
  DiagnosticOutputBuffer: array[0..0] of Char;

function Diagnostic: Integer;
var
  Block: Pointer;
begin
  Result := 2;
  if (ParamCount <> 2) or ((ParamStr(2) <> 'clean') and (ParamStr(2) <> 'leak')) then
    Exit;
  // Preserve the allocator's finalization messages even with redirected stdout.
  SetTextBuf(Output, DiagnosticOutputBuffer, SizeOf(DiagnosticOutputBuffer));
  RuntimeManager;
  GetMem(Block, 37);
  FillChar(Block^, 37, 17);
  if ParamStr(2) = 'clean' then
    FreeMem(Block);
  WriteLn('DIAGNOSTIC ', ParamStr(2), ' 37');
  Result := 0;
end;
{$endif}

function Run(Measure: Boolean):Integer;
var Mode:string; N,P,Window:Integer; R:TMemoryResult;
    Started,Stopped:Int64;
    Offset:Integer;
begin
  Result:=2;
  Offset:=Ord(Measure);
  if ParamCount<>3+Offset then Exit;
  Mode:=ParamStr(1+Offset);
  if not TryStrToInt(ParamStr(2+Offset),N) or not TryStrToInt(ParamStr(3+Offset),P) then Exit;
  if (N<1024) or (N>1000000) then Exit;
  if Mode='raw' then
  begin
    if (P<1) or (P>16) then Exit;
    Window:=0;
  end
  else if Mode='objects' then
  begin
    if (P<1) or (P>N) then Exit;
    Window:=P;
  end
  else if Mode='transfer' then
  begin
    if (P<1) or (P>4096) or (P>N) then Exit;
  end
  else if Mode='churn' then
  begin
    if (N>65536) or (P<1) or (P>600) then Exit;
  end
  else Exit;
  try
    WriteLn('ALLOCATOR ',Allocator);
    if Measure then
    begin
      RuntimeManager;
      SynchronizeMeasurement('BEFORE');
    end
    else
      MemorySnapshot('MEMORY_BEFORE');
    QueryPerformanceMicroSeconds(Started);
    if Mode='raw' then R:=RawWorkload(N,P)
    else if Mode='objects' then R:=ObjectWorkload(N,Window)
    else if Mode='transfer' then R:=TransferWorkload(N,P)
    else R:=ChurnWorkload(N,P*1000,ChurnSample);
    QueryPerformanceMicroSeconds(Stopped);
    if R.Allocations<>R.Releases then
      raise Exception.Create('Workload left outstanding allocations');
    WriteLn('ELAPSED_US ',Stopped-Started);
    WriteLn('CHECKSUM ',R.Checksum);
    WriteLn('ALLOCATIONS ',R.Allocations);
    WriteLn('RELEASES ',R.Releases);
    WriteLn('PEAK_OBJECTS ',R.PeakObjects);
    WriteLn('LIVE_OBJECTS ',R.LiveObjects);
    WriteLn('TRANSFERS ',R.Transfers);
    WriteLn('DESTROYED ',R.Destroyed);
    WriteLn('WRONG_THREAD ',R.WrongThread);
    WriteLn('CYCLES ',R.Cycles);
    WriteLn('LIVE_BLOCKS ',R.LiveBlocks);
    WriteLn('LIVE_BYTES ',R.LiveBytes);
    WriteLn('OBJECT_REFERENCE_BYTES ',SizeOf(Pointer)); // reference size, not instance
    if Measure then
      SynchronizeMeasurement('AFTER')
    else
      MemorySnapshot('MEMORY_AFTER');
    WriteLn('PASS Lab 24');
    Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 24 - memory')
  {$ifdef FPCMM_REPORTMEMORYLEAKS}
  else if ParamStr(1)='diagnostic' then ExitCode:=Diagnostic
  {$endif}
  else ExitCode:=Run(ParamStr(1)='measure');
end.
