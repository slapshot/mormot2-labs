unit lab.soa.contracts;
{$mode delphi}{$H+}
interface
uses
  mormot.core.base,
  mormot.core.interfaces;
type
  // Contratto condiviso: nessuna dipendenza da HTTP, REST, ORM o implementazione.
  ILabCalculator = interface(IInvokable)
    ['{B623C7AD-C720-43A2-9C6F-BA6C6A50C0EF}']
    function Add(A,B:Int64):Int64;
    function Echo(const Value:RawUtf8):RawUtf8;
    function Next:Integer;
    function Divide(A,B:Integer):Integer;
  end;
implementation
end.
