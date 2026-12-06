unit lab.poly.contracts;

{$mode delphi}{$H+}

interface

type
  // Contratto minimo: nessun ORM, HTTP, registry o lifetime manuale esposto.
  // Le implementazioni nel lab sono reference-counted (IInterface COM-style).
  ILabTransform = interface
    ['{B8B87353-10B9-4963-8769-3B93323A5828}']
    function Apply(Value: Int64): Int64;
  end;

implementation

end.
