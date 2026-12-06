unit lab.security.contracts;
{$mode delphi}{$H+}
interface
uses mormot.core.interfaces;
type
  // Il contratto non trasporta ruoli o identita' dichiarati dal chiamante:
  // l'autorizzazione e' responsabilita' del server, non della UI.
  ILabSecureCounter=interface(IInvokable)
    ['{DCF4A0AB-5F7A-4E3C-A30E-45EF3B8E6701}']
    function ReadValue:Integer;
    function Increment:Integer;
  end;
implementation
end.
