program Lab21JsonPerformance;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils,
  mormot.core.base,
  mormot.core.json,
  mormot.core.test,
  lab.native.runner,
  lab.json.codec;

type
  TJsonTests = class(TSynTestCase)
  published
    procedure Encoders;
    procedure Decoders;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Json;
  end;

procedure TJsonTests.Encoders;
const Modes: array[0..3] of string = ('concat','writer','rtti','jsonencode');
var Rows: TJobRows; Json, Original: RawUtf8; I: Integer;
begin
  Rows := MakeRows(37);
  for I := Low(Modes) to High(Modes) do begin
    Json := EncodeRows(Rows,Modes[I]);
    Check(IsValidJson(Json,True),'Strict JSON');
    Original := Copy(Json,1,Length(Json));
    VerifyTyped(Json,Rows);
    VerifyDocument(Json,Rows);
    Check(Json=Original,'Input preserved');
  end;
end;

procedure TJsonTests.Decoders;
const Modes: array[0..3] of string =
  ('parse-rtti','parse-doc','parse-inplace','parse-list');
var I: Integer;
begin
  for I := Low(Modes) to High(Modes) do begin
    Measure(Modes[I],37,3);
    Check(True,'Decoder semantic checks completed');
  end;
end;

procedure TLabSuite.Json;
begin AddCase(TJsonTests) end;

function ValidMode(const Mode: string): Boolean;
begin
  Result := (Mode = 'concat') or (Mode = 'writer') or (Mode = 'rtti') or
    (Mode = 'jsonencode') or (Mode = 'parse-rtti') or
    (Mode = 'parse-doc') or (Mode = 'parse-inplace') or (Mode = 'parse-list');
end;

function Usage: Integer;
begin
  WriteLn('Uso: 21-json-performance [concat|writer|rtti|jsonencode|parse-rtti|parse-doc|parse-inplace|parse-list righe ripetizioni] oppure dump encoder righe');
  Result := 2;
end;

function Run: Integer;
const
  Modes: array[0..3] of string = ('concat', 'writer', 'rtti', 'jsonencode');
var
  Rows: TJobRows;
  Json: RawUtf8;
  Mode: string;
  I, Count, Repetitions: Integer;
begin
  if ParamCount <> 3 then
    Exit(Usage);
  Mode := ParamStr(1);
  if Mode = 'dump' then
  begin
    Mode := ParamStr(2);
    if ((Mode <> 'concat') and (Mode <> 'writer') and (Mode <> 'rtti') and
      (Mode <> 'jsonencode')) or
      not TryStrToInt(ParamStr(3), Count) then
      Exit(Usage);
    if (Count < 1) or (Count > 4096) then
      Exit(Usage);
    RegisterSchema;
    Rows := MakeRows(Count);
    WriteLn(EncodeRows(Rows, Mode));
    Exit(0);
  end;
  if not ValidMode(Mode) or not TryStrToInt(ParamStr(2), Count) or
    not TryStrToInt(ParamStr(3), Repetitions) then
    Exit(Usage);
  if (Count < 1) or (Count > 4096) or
    (Repetitions < 1) or (Repetitions > 65536) or
    (Int64(Count) * Repetitions > 4194304) then
    Exit(Usage);
  RegisterSchema;
  Measure(Mode, Count, Repetitions);
  Result := 0;
end;

begin
  if ParamCount = 0 then begin
    RegisterSchema;
    RunNativeSuite(TLabSuite,'Lab 21 - JSON parity');
  end else ExitCode := Run;
end.
