unit lab.poly.impl;

{$mode delphi}{$H+}

interface

uses
  lab.poly.contracts;

type
  // Un unico oggetto implementa l'interfaccia e il metodo virtuale.
  // Il confronto dei due dispatch non introduce oggetti/cache diversi.
  TLabTransformBase = class(TInterfacedObject, ILabTransform)
  public
    function Apply(Value: Int64): Int64; virtual; abstract;
  end;

  TLabAlphaTransform = class(TLabTransformBase)
  public
    function Apply(Value: Int64): Int64; override;
  end;

  TLabBetaTransform = class(TLabTransformBase)
  public
    function Apply(Value: Int64): Int64; override;
  end;

// Baseline con branch esplicito e chiamata a funzione, non un dispatch virtuale.
// Non dedurre il costo puro dell'interfaccia dalla differenza con questa baseline.
function AlphaDirect(Value: Int64): Int64;
function BetaDirect(Value: Int64): Int64;

implementation

function AlphaDirect(Value: Int64): Int64;
begin
  Result := ((Value * 33) xor 17) and $FFFF;
end;

function BetaDirect(Value: Int64): Int64;
begin
  Result := ((Value * 17) xor 23) and $FFFF;
end;

function TLabAlphaTransform.Apply(Value: Int64): Int64;
begin
  Result := ((Value * 33) xor 17) and $FFFF;
end;

function TLabBetaTransform.Apply(Value: Int64): Int64;
begin
  Result := ((Value * 17) xor 23) and $FFFF;
end;

end.
