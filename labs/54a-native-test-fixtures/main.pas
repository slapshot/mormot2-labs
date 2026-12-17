program NativeTestFixtures;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  lab.native.runner;

type
  EInvalidCapacity = class(Exception);

  // Synthetic domain fixture. Contract: positive capacity; initial value 0;
  // successful increment adds exactly 1; rejection leaves value unchanged.
  TBoundedCounter = class
  private
    FCapacity: Integer;
    FValue: Integer;
  public
    constructor Create(ACapacity: Integer);
    function TryIncrement: Boolean;
    property Value: Integer read FValue;
  end;

  TCounterContractTests = class(TSynTestCase)
  private
    FCounter: TBoundedCounter;
    procedure CreateInvalidCounter(const Params: array of const);
  protected
    procedure MethodSetup; override;
    procedure MethodCleanUp; override;
    procedure CleanUp; override;
  published
    procedure StartsEmpty;
    procedure RejectsAtLimit;
    procedure RejectsInvalidCapacity;
  end;

  TFixtureSuite = class(TSynTestsLogged)
  published
    procedure CounterContracts;
  end;

constructor TBoundedCounter.Create(ACapacity: Integer);
begin
  inherited Create;
  if ACapacity <= 0 then
    raise EInvalidCapacity.Create('Capacity must be positive');
  FCapacity := ACapacity;
  FValue := 0;
end;

function TBoundedCounter.TryIncrement: Boolean;
begin
  Result := FValue < FCapacity;
  if Result then
    Inc(FValue);
end;

procedure TCounterContractTests.MethodSetup;
begin
  inherited MethodSetup;
  FCounter := TBoundedCounter.Create(2);
end;

procedure TCounterContractTests.MethodCleanUp;
begin
  FreeAndNil(FCounter);
  inherited MethodCleanUp;
end;

procedure TCounterContractTests.CleanUp;
begin
  // Idempotent fallback: the runner may call CleanUp more than once.
  FreeAndNil(FCounter);
  inherited CleanUp;
end;

procedure TCounterContractTests.CreateInvalidCounter(
  const Params: array of const);
begin
  TBoundedCounter.Create(0).Free;
end;

procedure TCounterContractTests.StartsEmpty;
begin
  CheckEqual(FCounter.Value, 0, 'Initial value');
  Check(FCounter.TryIncrement, 'First increment accepted');
  CheckEqual(FCounter.Value, 1, 'Exactly one increment');
end;

procedure TCounterContractTests.RejectsAtLimit;
begin
  CheckEqual(FCounter.Value, 0, 'Fresh method fixture');
  Check(FCounter.TryIncrement, 'First increment accepted');
  Check(FCounter.TryIncrement, 'Second increment accepted');
  CheckEqual(FCounter.Value, 2, 'Capacity reached');
  CheckNot(FCounter.TryIncrement, 'Increment at capacity rejected');
  CheckEqual(FCounter.Value, 2, 'Rejected increment must not mutate state');
end;

procedure TCounterContractTests.RejectsInvalidCapacity;
begin
  CheckRaised(CreateInvalidCounter, [], EInvalidCapacity,
    'Zero capacity rejected');
  CheckEqual(FCounter.Value, 0, 'Independent method fixture');
end;

procedure TFixtureSuite.CounterContracts;
begin
  AddCase(TCounterContractTests);
end;

begin
  RunNativeSuite(TFixtureSuite, 'Lab 54A - Native test fixtures');
end.
