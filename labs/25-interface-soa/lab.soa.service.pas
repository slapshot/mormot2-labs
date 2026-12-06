unit lab.soa.service;
{$mode delphi}{$H+}
interface
uses
  mormot.core.base,
  mormot.core.interfaces,
  lab.soa.contracts;
type
  // Il framework possiede le istanze registrate; mai Free manuale del servizio.
  TLabCalculator=class(TInjectableObject,ILabCalculator)
  private
    FCounter:Integer;
    FLock:TRTLCriticalSection;
  public
    constructor Create; override;
    destructor Destroy; override;
    function Add(A,B:Int64):Int64;
    function Echo(const Value:RawUtf8):RawUtf8;
    function Next:Integer;
    function Divide(A,B:Integer):Integer;
  end;
implementation
uses SysUtils;
constructor TLabCalculator.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;
destructor TLabCalculator.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;
function TLabCalculator.Add(A,B:Int64):Int64;
begin
  if ((B>0) and (A>High(Int64)-B)) or ((B<0) and (A<Low(Int64)-B)) then
    raise Exception.Create('Addition overflow');
  Result:=A+B;
end;
function TLabCalculator.Echo(const Value:RawUtf8):RawUtf8;
begin
  Result:=Value;
end;
function TLabCalculator.Next:Integer;
begin
  // sicShared permette chiamate concorrenti: proteggere lo stato mutabile.
  EnterCriticalSection(FLock);
  try
    if FCounter=High(Integer) then raise Exception.Create('Counter exhausted');
    Inc(FCounter);
    Result:=FCounter;
  finally LeaveCriticalSection(FLock) end;
end;
function TLabCalculator.Divide(A,B:Integer):Integer;
begin
  if B=0 then raise Exception.Create('Division by zero');
  if (A=Low(Integer)) and (B=-1) then raise Exception.Create('Division overflow');
  Result:=A div B;
end;
end.
