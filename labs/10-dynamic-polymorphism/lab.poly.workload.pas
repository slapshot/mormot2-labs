unit lab.poly.workload;

{$mode delphi}{$H+}

interface

uses
  lab.poly.contracts,
  lab.poly.impl;

const
  LAB_DATA_COUNT = 4096;
  LAB_DATA_MASK = LAB_DATA_COUNT - 1;

type
  TLabDispatchKind = (dkDirectBranch, dkVirtual, dkInterface, dkInterfaceRebind);

  // Il dataset e le istanze vengono creati fuori dai loop misurati.
  // FBorrowed e' SEMPRE un alias non owning: FInterfaces mantiene vive
  // le stesse istanze di TInterfacedObject, sino a Destroy.
  // Non e' thread-safe: ogni benchmark usa un'istanza sul proprio thread.
  TLabWorkload = class
  private
    FInterfaces: array[0..1] of ILabTransform;
    FBorrowed: array[0..1] of TLabTransformBase;
    FValues: array[0..LAB_DATA_COUNT - 1] of Int64;
    FChoices: array[0..LAB_DATA_COUNT - 1] of Byte;
    FCounts: array[0..1] of Integer;
  public
    constructor Create(Seed: Cardinal);
    destructor Destroy; override;
    function Run(Kind: TLabDispatchKind; Iterations: Int64): Int64;
    function ReferenceChecksum(Iterations: Int64): Int64;
    function SelectionCount(Choice: Integer): Integer;
  end;

implementation

uses
  SysUtils;

constructor TLabWorkload.Create(Seed: Cardinal);
var
  I: Integer;
  State: Cardinal;
begin
  inherited Create;

  // Dopo l'assegnazione alle interfacce la proprieta' e' del refcount.
  // Mai chiamare Free su FBorrowed, ne' conservarlo oltre questo workload.
  FBorrowed[0] := TLabAlphaTransform.Create;
  FInterfaces[0] := FBorrowed[0];
  FBorrowed[1] := TLabBetaTransform.Create;
  FInterfaces[1] := FBorrowed[1];

  // Scelta dinamica, deterministica e dipendente dal seed dell'utente.
  // Precalcolata per evitare di misurare il generatore casuale nel loop.
  State := Seed xor Cardinal($9E3779B9);
  for I := 0 to LAB_DATA_COUNT - 1 do
  begin
    State := State * Cardinal(1664525) + Cardinal(1013904223);
    FValues[I] := (State shr 10) and 1023;
    FChoices[I] := Byte((State shr 23) and 1);
    Inc(FCounts[FChoices[I]]);
  end;
  if (FCounts[0] = 0) or (FCounts[1] = 0) then
    raise Exception.Create('Both concrete implementations must be selected');
end;

destructor TLabWorkload.Destroy;
begin
  // Invalidiamo prima i borrowed pointers; i ref COM liberano le istanze.
  FBorrowed[0] := nil;
  FBorrowed[1] := nil;
  FInterfaces[0] := nil;
  FInterfaces[1] := nil;
  inherited Destroy;
end;

function TLabWorkload.SelectionCount(Choice: Integer): Integer;
begin
  if (Choice < 0) or (Choice > 1) then
    raise ERangeError.Create('Choice must be 0 or 1');
  Result := FCounts[Choice];
end;

function TLabWorkload.ReferenceChecksum(Iterations: Int64): Int64;
var
  I: Int64;
  Slot: Integer;
begin
  Result := 0;
  for I := 0 to Iterations - 1 do
  begin
    Slot := Integer(I and LAB_DATA_MASK);
    if FChoices[Slot] = 0 then
      Inc(Result, AlphaDirect(FValues[Slot]))
    else
      Inc(Result, BetaDirect(FValues[Slot]));
  end;
end;

function TLabWorkload.Run(Kind: TLabDispatchKind; Iterations: Int64): Int64;
var
  I: Int64;
  Slot, Choice: Integer;
  Current: ILabTransform;
begin
  Result := 0;
  Current := nil;
  // Il case e' esterno al loop per non gonfiare il dispatch con il
  // controllo sulla modalita' del benchmark. Choice resta runtime.
  case Kind of
    dkDirectBranch:
      for I := 0 to Iterations - 1 do
      begin
        Slot := Integer(I and LAB_DATA_MASK);
        if FChoices[Slot] = 0 then
          Inc(Result, AlphaDirect(FValues[Slot]))
        else
          Inc(Result, BetaDirect(FValues[Slot]));
      end;
    dkVirtual:
      for I := 0 to Iterations - 1 do
      begin
        Slot := Integer(I and LAB_DATA_MASK);
        Choice := FChoices[Slot];
        Inc(Result, FBorrowed[Choice].Apply(FValues[Slot]));
      end;
    dkInterface:
      for I := 0 to Iterations - 1 do
      begin
        Slot := Integer(I and LAB_DATA_MASK);
        Choice := FChoices[Slot];
        Inc(Result, FInterfaces[Choice].Apply(FValues[Slot]));
      end;
    dkInterfaceRebind:
      for I := 0 to Iterations - 1 do
      begin
        Slot := Integer(I and LAB_DATA_MASK);
        Choice := FChoices[Slot];
        // Rebind COM-style per iterazione: il numero effettivo di
        // _AddRef/_Release nel codice -O2 va verificato nell'assembler.
        Current := FInterfaces[Choice];
        Inc(Result, Current.Apply(FValues[Slot]));
      end;
  else
    raise ERangeError.Create('Unknown dispatch kind');
  end;
  Current := nil;
end;

end.
