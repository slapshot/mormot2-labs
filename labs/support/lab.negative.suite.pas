unit lab.negative.suite;

{$mode delphi}{$H+}

interface

uses
  mormot.core.test;

type
  // Preserve the actual positive runner and expose its failed-entry list.
  TNegativeSuite = class(TSynTestsLogged)
  public
    function Run: Boolean; override;
  end;

implementation

uses
  SysUtils, mormot.core.base;

function OneLine(const Text: string): string;
begin
  Result := StringReplace(Text, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, '|', '/', [rfReplaceAll]);
end;

function TNegativeSuite.Run: Boolean;
var
  I: Integer;
  Filter: TRawUtf8DynArray;
  Entry: TSynTestFailed;
begin
  if GetEnvironmentVariable('LAB_NEG_MODE') = 'unmatched' then
  begin
    SetLength(Filter, 1);
    Filter[0] := 'LAB54_NONEXISTENT_TEST_8C46';
    Restrict := Filter;
  end;
  Result := inherited Run;
  for I := 0 to FailedCount - 1 do
  begin
    Entry := Failed[I];
    WriteLn('NEG_ENTRY|', OneLine(Entry.TestName), '|', OneLine(Entry.Error));
  end;
end;

end.
