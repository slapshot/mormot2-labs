program Lab01Ownership;

{$mode delphi}{$H+}

uses
  SysUtils,
  mormot.core.base;

var
  GDestroyed: Integer = 0;

type
  // Una classe normale richiede un proprietario esplicito e Free.
  TManagedObject = class(TSynPersistent)
  public
    destructor Destroy; override;
  end;

  // Interfaccia COM-style (non CORBA): TInterfacedPersistent gestisce il refcount.
  ICounter = interface
    ['{EFCF10C4-F1F2-4F41-8E25-6B793BF29B4D}']
    function Value: Integer;
  end;

  TCounter = class(TInterfacedPersistent, ICounter)
  private
    FValue: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function Value: Integer;
  end;

destructor TManagedObject.Destroy;
begin
  Inc(GDestroyed);
  inherited Destroy;
end;

constructor TCounter.Create;
begin
  inherited Create;
  FValue := 42;
end;

destructor TCounter.Destroy;
begin
  Inc(GDestroyed);
  inherited Destroy;
end;

function TCounter.Value: Integer;
begin
  Result := FValue;
end;

var
  Manual: TManagedObject;
  Counter: ICounter;
begin
  Manual := TManagedObject.Create;
  try
    WriteLn('Manual object allocated');
  finally
    Manual.Free; // La classe non viene liberata automaticamente a fine scope.
  end;

  Counter := TCounter.Create;
  if Counter.Value <> 42 then
    raise Exception.Create('Unexpected interface result');

  // Il riferimento interface è l'unico owner: NON chiamare TCounter.Free.
  Counter := nil;
  if GDestroyed <> 2 then
    raise Exception.CreateFmt('Expected 2 destructions, got %d', [GDestroyed]);

  WriteLn('PASS Lab 01: manual ownership and interface refcounting');
end.
