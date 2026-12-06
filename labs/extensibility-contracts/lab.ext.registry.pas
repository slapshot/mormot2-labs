unit lab.ext.registry;

{$mode delphi}{$H+}

interface

uses
  mormot.core.base,
  lab.ext.contracts;

type
  TLabPolicyEntry = record
    Key: RawUtf8;
    Evaluator: ILabPolicy;
  end;

  // Registrazione single-thread prima dell'avvio; lookup read-only dopo Freeze.
  // Questo lab NON dimostra memory ordering sotto concorrenza.
  TPolicyRegistry = class
  private
    FEntries: array of TLabPolicyEntry;
    FFrozen: Boolean;
  public
    procedure RegisterPolicy(const Key: RawUtf8; const Evaluator: ILabPolicy);
    procedure Freeze;
    function Resolve(const Key: RawUtf8): ILabPolicy;
    property Frozen: Boolean read FFrozen;
  end;

implementation

uses
  SysUtils;

procedure TPolicyRegistry.RegisterPolicy(const Key: RawUtf8;
  const Evaluator: ILabPolicy);
var
  I, N: Integer;
begin
  if FFrozen then
    raise Exception.Create('Policy registry frozen');
  if (Key = '') or (Evaluator = nil) then
    raise Exception.Create('Policy key and evaluator are required');

  for I := 0 to High(FEntries) do
    if FEntries[I].Key = Key then
      raise Exception.Create('Duplicate policy key');

  N := Length(FEntries);
  SetLength(FEntries, N + 1);
  FEntries[N].Key := Key;
  FEntries[N].Evaluator := Evaluator;
end;

procedure TPolicyRegistry.Freeze;
begin
  FFrozen := True;
end;

function TPolicyRegistry.Resolve(const Key: RawUtf8): ILabPolicy;
var
  I: Integer;
begin
  if not FFrozen then
    raise Exception.Create('Registry must be frozen before resolution');

  for I := 0 to High(FEntries) do
    if FEntries[I].Key = Key then
      Exit(FEntries[I].Evaluator);

  raise Exception.Create('Unknown policy key');
end;

end.
