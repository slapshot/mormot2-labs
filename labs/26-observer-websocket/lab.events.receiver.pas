unit lab.events.receiver;
{$mode delphi}{$H+}
interface
uses mormot.core.base,mormot.rest.core,mormot.rest.client,lab.events.contracts;
type
  // Adapter lato subscriber, invocato dal thread WebSocket del client.
  // Il puntatore concreto e' preso in prestito finche' vive ILabEventSink.
  TLabEventReceiver=class(TInterfacedCallback,ILabEventSink)
  private
    FLock:TRTLCriticalSection;
    FCount:Integer;
    FSum:Int64;
  public
    constructor Create(Rest:TRest;const Guid:TGuid);reintroduce;
    destructor Destroy;override;
    function OnEvent(Sequence:Integer;const Payload:RawUtf8):Integer;
    procedure Snapshot(out Count:Integer;out Sum:Int64);
  end;
implementation
uses SysUtils;
constructor TLabEventReceiver.Create(Rest:TRest;const Guid:TGuid);
begin
  // Inizializzare il lock prima del costruttore base, che associa il REST
  // client e il GUID. La registrazione remota avviene con Subscribe.
  InitCriticalSection(FLock);
  inherited Create(Rest,Guid);
end;
destructor TLabEventReceiver.Destroy;
begin
  // Prima notificare il rilascio; mantenere il lock valido fino a quel punto.
  // Il runner non rilascia il sink durante una consegna in volo.
  try
    CallbackRestUnregister;
  finally
    DoneCriticalSection(FLock);
    inherited Destroy;
  end;
end;
function TLabEventReceiver.OnEvent(Sequence:Integer;const Payload:RawUtf8):Integer;
begin
  EnterCriticalSection(FLock);
  try
    // Un publisher sequenziale; la sequenza rileva omissioni e duplicati.
    if (Sequence<>FCount+1) or (Payload<>EventPayload) then
      raise Exception.Create('Unexpected event');
    Inc(FCount);
    Inc(FSum,Sequence);
    Result:=Sequence;
  finally LeaveCriticalSection(FLock) end;
end;
procedure TLabEventReceiver.Snapshot(out Count:Integer;out Sum:Int64);
begin
  EnterCriticalSection(FLock);
  try Count:=FCount; Sum:=FSum
  finally LeaveCriticalSection(FLock) end;
end;
end.
