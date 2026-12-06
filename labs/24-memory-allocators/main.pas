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
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Memory;
  end;
procedure TMemoryTests.RawParity;
const N=1024;
var A,B:TMemoryResult;
begin
  A:=RawWorkload(N,1); B:=RawWorkload(N,4);
  Check(A.Checksum=QWord(N)*(N+1),'Expected checksum');
  Check(A.Allocations=N+N div 2,'Refill count');
  Check(B.Checksum=A.Checksum,'Parallel checksum');
  Check(B.Allocations=A.Allocations,'Parallel allocation count');
end;
procedure TMemoryTests.BoundedObjects;
const N=1024;
var A:TMemoryResult;
begin
  A:=ObjectWorkload(N,63);
  Check(A.Checksum=QWord(N)*(N+1) div 2,'Expected checksum');
  Check(A.Allocations=N,'Allocation count');
  Check(A.PeakObjects=63,'Bounded lifetime');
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
function Run:Integer;
var Mode:string; N,P,Window:Integer; R:TMemoryResult;
    Started,Stopped:Int64;
begin
  Result:=2;
  if ParamCount<>3 then Exit;
  Mode:=ParamStr(1);
  if not TryStrToInt(ParamStr(2),N) or not TryStrToInt(ParamStr(3),P) then Exit;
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
  else Exit;
  try
    WriteLn('ALLOCATOR ',Allocator);
    MemorySnapshot('MEMORY_BEFORE');
    QueryPerformanceMicroSeconds(Started);
    if Mode='raw' then R:=RawWorkload(N,P)
    else R:=ObjectWorkload(N,Window);
    QueryPerformanceMicroSeconds(Stopped);
    WriteLn('ELAPSED_US ',Stopped-Started);
    WriteLn('CHECKSUM ',R.Checksum);
    WriteLn('ALLOCATIONS ',R.Allocations);
    WriteLn('PEAK_OBJECTS ',R.PeakObjects);
    WriteLn('OBJECT_REFERENCE_BYTES ',SizeOf(Pointer)); // reference size, not instance
    MemorySnapshot('MEMORY_AFTER');
    WriteLn('PASS Lab 24');
    Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 24 - memory')
  else ExitCode:=Run;
end.
