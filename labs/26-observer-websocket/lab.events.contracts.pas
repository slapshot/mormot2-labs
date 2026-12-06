unit lab.events.contracts;
{$mode delphi}{$H+}
interface
uses mormot.core.base,mormot.core.interfaces,mormot.soa.core;
const
  // Fixture deterministica, nessuna informazione relativa ad asset reali.
  EventPayload:RawUtf8='heartbeat:healthy';
  MaxSubscribers=8;
type
  // Un risultato rende la callback sincrona: conferma applicativa,
  // non una garanzia di consegna durabile o exactly-once.
  ILabEventSink=interface(IInvokable)
    ['{9EB79207-01A4-4B29-A798-09BBD2A02215}']
    function OnEvent(Sequence:Integer;const Payload:RawUtf8):Integer;
  end;
  // Il framework notifica il rilascio delle callback tramite l'interfaccia base.
  ILabEventBus=interface(IServiceWithCallbackReleased)
    ['{58ACBB51-9DA6-4F5E-A64E-DFB15B2E1BB8}']
    function Subscribe(const Sink:ILabEventSink):Integer;
    function Unsubscribe(Token:Integer):Boolean;
    function SubscriberCount:Integer;
    function Publish(Sequence:Integer;const Payload:RawUtf8):Integer;
  end;
implementation
initialization
  TInterfaceFactory.RegisterInterfaces([TypeInfo(ILabEventSink),TypeInfo(ILabEventBus)]);
end.
