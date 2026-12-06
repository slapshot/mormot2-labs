unit lab.events.bus;
{$mode delphi}{$H+}
interface
uses mormot.core.base,mormot.core.interfaces,lab.events.contracts;
type
  TSubscription=record
    Token:Integer;
    Sink:ILabEventSink;
  end;
  // Registry bounded, possiede riferimenti forti ai subscriber. Un token
  // non viene riutilizzato: una callback fallita non elimina un nuovo slot.
  TLabEventBus=class(TInjectableObject,ILabEventBus)
  private
    FLock:TRTLCriticalSection;
    FSlots:array[1..MaxSubscribers] of TSubscription;
    FLastToken:Integer;
  public
    constructor Create;override;
    destructor Destroy;override;
    function Subscribe(const Sink:ILabEventSink):Integer;
    function Unsubscribe(Token:Integer):Boolean;
    function SubscriberCount:Integer;
    function Publish(Sequence:Integer;const Payload:RawUtf8):Integer;
    procedure CallbackReleased(const Callback:IInvokable;const InterfaceName:RawUtf8);
  end;
implementation
uses SysUtils;
constructor TLabEventBus.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
end;
destructor TLabEventBus.Destroy;
var I:Integer;
begin
  // Composition root: HTTP e worker devono essere terminati prima del bus.
  for I:=Low(FSlots) to High(FSlots) do FSlots[I].Sink:=nil;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;
function TLabEventBus.Subscribe(const Sink:ILabEventSink):Integer;
var I,Empty:Integer;
begin
  if Sink=nil then raise Exception.Create('Missing subscriber');
  EnterCriticalSection(FLock);
  try
    Empty:=0;
    for I:=Low(FSlots) to High(FSlots) do
    begin
      if Pointer(FSlots[I].Sink)=Pointer(Sink) then
        raise Exception.Create('Duplicate subscriber');
      if (Empty=0) and (FSlots[I].Sink=nil) then Empty:=I;
    end;
    if Empty=0 then raise Exception.Create('Subscriber capacity reached');
    if FLastToken=High(Integer) then raise Exception.Create('Token exhausted');
    Inc(FLastToken);
    FSlots[Empty].Token:=FLastToken;
    FSlots[Empty].Sink:=Sink;
    Result:=FLastToken;
  finally LeaveCriticalSection(FLock) end;
end;
function TLabEventBus.Unsubscribe(Token:Integer):Boolean;
var I:Integer; Removed:ILabEventSink;
begin
  Result:=False;
  if Token<=0 then Exit;
  EnterCriticalSection(FLock);
  try
    for I:=Low(FSlots) to High(FSlots) do
      if FSlots[I].Token=Token then
      begin
        // Il riferimento temporaneo evita l'ultimo Release sotto il lock.
        Removed:=FSlots[I].Sink;
        FSlots[I].Sink:=nil;
        FSlots[I].Token:=0;
        Result:=True;
        Break;
      end;
  finally LeaveCriticalSection(FLock) end;
  Removed:=nil;
end;
function TLabEventBus.SubscriberCount:Integer;
var I:Integer;
begin
  Result:=0;
  EnterCriticalSection(FLock);
  try
    for I:=Low(FSlots) to High(FSlots) do
      if FSlots[I].Sink<>nil then Inc(Result);
  finally LeaveCriticalSection(FLock) end;
end;
procedure TLabEventBus.CallbackReleased(const Callback:IInvokable;const InterfaceName:RawUtf8);
var I,Token:Integer;
begin
  if InterfaceName<>'ILabEventSink' then Exit;
  Token:=0;
  EnterCriticalSection(FLock);
  try
    for I:=Low(FSlots) to High(FSlots) do
      if Pointer(FSlots[I].Sink)=Pointer(Callback) then
      begin Token:=FSlots[I].Token; Break end;
  finally LeaveCriticalSection(FLock) end;
  if Token<>0 then Unsubscribe(Token);
end;
function TLabEventBus.Publish(Sequence:Integer;const Payload:RawUtf8):Integer;
var Snapshot:array[1..MaxSubscribers] of TSubscription;
    I:Integer;
begin
  if (Sequence<=0) or (Length(Payload)>256) then raise Exception.Create('Invalid event');
  // Snapshot mantiene in vita le callback mentre il lock del registry
  // viene rilasciato. Unsubscribe non annulla consegne gia' in volo.
  EnterCriticalSection(FLock);
  try
    for I:=Low(FSlots) to High(FSlots) do Snapshot[I]:=FSlots[I];
  finally LeaveCriticalSection(FLock) end;
  Result:=0;
  for I:=Low(Snapshot) to High(Snapshot) do
    if Snapshot[I].Sink<>nil then
    try
      if Snapshot[I].Sink.OnEvent(Sequence,Payload)<>Sequence then
        raise Exception.Create('Invalid acknowledgement');
      Inc(Result);
    except
      // Un subscriber guasto non deve impedire le consegne agli altri.
      // Nessun retry implicito: la callback potrebbe aver gia' avuto effetto.
      Unsubscribe(Snapshot[I].Token);
    end;
end;
end.
