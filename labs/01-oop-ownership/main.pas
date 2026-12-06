program Lab01Ownership;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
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

type
  TLabCase = class(TSynTestCase)
  published
    procedure OwnershipAndReferences;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TLabCase.OwnershipAndReferences;
var
  Manual: TManagedObject;
  Counter, Second: ICounter;
begin
  GDestroyed := 0;
  Manual := TManagedObject.Create;
  try
    WriteLn('Manual object allocated');
  finally
    Manual.Free; // La classe non viene liberata automaticamente a fine scope.
  end;

  Counter := TCounter.Create;
  Check(Counter.Value = 42, 'Interface result');
  Check(GDestroyed = 1, 'Explicit owner released');
  Second := Counter;

  // Il riferimento interface è l'unico owner: NON chiamare TCounter.Free.
  Counter := nil;
  Check(GDestroyed = 1, 'Second reference keeps instance alive');
  Second := nil;
  Check(GDestroyed = 2, 'Last reference releases instance');

end;

procedure TLabSuite.Behaviors;
begin
  AddCase(TLabCase);
end;

begin
  TLabSuite.RunAsConsole('Lab 01 - native regression');
end.
