unit lab.security.service;
{$mode delphi}{$H+}
interface
uses mormot.core.interfaces,lab.security.contracts;
type
  // Servizio condiviso: la policy SOA viene configurata prima di pubblicarlo.
  // Il dominio non conosce utenti, HTTP, database o credenziali.
  TLabSecureCounter=class(TInjectableObject,ILabSecureCounter)
  private
    FLock:TRTLCriticalSection;
    FValue:Integer;
  public
    constructor Create;override;
    destructor Destroy;override;
    function ReadValue:Integer;
    function Increment:Integer;
  end;
implementation
uses SysUtils;
constructor TLabSecureCounter.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;
destructor TLabSecureCounter.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited Destroy;
end;
function TLabSecureCounter.ReadValue:Integer;
begin
  EnterCriticalSection(FLock);
  try Result:=FValue
  finally LeaveCriticalSection(FLock) end;
end;
function TLabSecureCounter.Increment:Integer;
begin
  EnterCriticalSection(FLock);
  try
    if FValue=High(Integer) then raise Exception.Create('Counter exhausted');
    Inc(FValue); Result:=FValue;
  finally LeaveCriticalSection(FLock) end;
end;
end.
