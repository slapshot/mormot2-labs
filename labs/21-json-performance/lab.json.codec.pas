unit lab.json.codec;

{$mode delphi}{$H+}{$codepage utf8}

interface

uses
  mormot.core.base;

type
  // Importi interi in centesimi: niente arrotondamenti floating point.
  TJobRow = record
    Id: Integer;
    AmountCents: Integer;
    LabelText: RawUtf8;
  end;
  TJobRows = array of TJobRow;

procedure RegisterSchema;
function MakeRows(Count: Integer): TJobRows;
function EncodeRows(const Rows: TJobRows; const Mode: string): RawUtf8;
procedure VerifyTyped(const Json: RawUtf8; const Expected: TJobRows);
procedure VerifyDocument(const Json: RawUtf8; const Expected: TJobRows);
procedure Measure(const Mode: string; Count, Repetitions: Integer);

implementation

uses
  SysUtils,
  mormot.core.text,
  mormot.core.rtti,
  mormot.core.json,
  mormot.core.variants;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    raise Exception.Create(Msg);
end;

procedure RegisterSchema;
begin
  // FPC stabile non offre RTTI estesa per tutti i campi dei record.
  // Registrazione unica prima dei test e delle misure.
  Rtti.RegisterFromText(TypeInfo(TJobRows),
    'Id:integer; AmountCents:integer; LabelText:RawUtf8');
end;

function MakeRows(Count: Integer): TJobRows;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
  begin
    Result[I].Id := I + 1;
    Result[I].AmountCents := (I mod 20001) - 10000;
    case I mod 4 of
      0: Result[I].LabelText := 'camera standard';
      1: Result[I].LabelText := 'caffè "mare"';
      2: Result[I].LabelText := 'path\unit'#10'test'#9'fine';
      3: Result[I].LabelText := '';
    end;
  end;
end;

function EncodeRows(const Rows: TJobRows; const Mode: string): RawUtf8;
var
  I: Integer;
  W: TJsonWriter;
  Stack: TTextWriterStackBuffer;
begin
  if Mode = 'rtti' then
    Exit(DynArraySaveJson(Rows, TypeInfo(TJobRows)));
  if Mode = 'concat' then
  begin
    Result := '[';
    for I := 0 to High(Rows) do
    begin
      if I <> 0 then
        Result := Result + ',';
      Result := Result + '{"Id":' + Int64ToUtf8(Rows[I].Id) +
        ',"AmountCents":' + Int64ToUtf8(Rows[I].AmountCents) +
        ',"LabelText":' + QuotedStrJson(Rows[I].LabelText) + '}';
    end;
    Result := Result + ']';
    Exit;
  end;
  if (Mode <> 'writer') and (Mode <> 'jsonencode') then
    raise Exception.Create('Encoder sconosciuto');
  W := TJsonWriter.CreateOwnedStream(Stack);
  try
    W.Add('[');
    for I := 0 to High(Rows) do
    begin
      if I <> 0 then
        W.Add(',');
      if Mode = 'jsonencode' then
      begin
        // JsonEncode crea un oggetto per record; il writer assembla l'array.
        W.AddString(JsonEncode(['Id', Rows[I].Id, 'AmountCents',
          Rows[I].AmountCents, 'LabelText', Rows[I].LabelText]));
        Continue;
      end;
      W.AddShort('{"Id":');
      W.Add(PtrInt(Rows[I].Id));
      W.AddShort(',"AmountCents":');
      W.Add(PtrInt(Rows[I].AmountCents));
      W.AddShort(',"LabelText":');
      W.AddJsonString(Rows[I].LabelText);
      W.Add('}');
    end;
    W.Add(']');
    Result := W.Text;
  finally
    W.Free;
  end;
end;

procedure CheckTyped(const Actual, Expected: TJobRows);
var
  I: Integer;
begin
  Require(Length(Actual) = Length(Expected), 'Numero record errato');
  for I := 0 to High(Expected) do
    Require((Actual[I].Id = Expected[I].Id) and
      (Actual[I].AmountCents = Expected[I].AmountCents) and
      (Actual[I].LabelText = Expected[I].LabelText), 'Record differente');
end;

procedure CheckDocument(const Doc: TDocVariantData; const Expected: TJobRows);
var
  I: Integer;
  Row: PDocVariantData;
  Values: TVariantDynArray;
begin
  Require((Doc.Kind = dvArray) and (Doc.Count = Length(Expected)),
    'Documento non corrispondente');
  Values := Doc.Values;
  for I := 0 to High(Expected) do
  begin
    Require(_SafeObject(Values[I], Row), 'Oggetto JSON mancante');
    Require((Row^.Count = 3) and (Row^.I['Id'] = Expected[I].Id) and
      (Row^.I['AmountCents'] = Expected[I].AmountCents) and
      (Row^.U['LabelText'] = Expected[I].LabelText), 'Documento differente');
  end;
end;

procedure VerifyTyped(const Json: RawUtf8; const Expected: TJobRows);
var
  Actual: TJobRows;
begin
  Require(DynArrayLoadJson(Actual, Json, TypeInfo(TJobRows), nil, False),
    'Parsing RTTI fallito');
  CheckTyped(Actual, Expected);
end;

procedure VerifyDocument(const Json: RawUtf8; const Expected: TJobRows);
var
  Doc: TDocVariantData;
begin
  Doc := Default(TDocVariantData);
  try
    Require(Doc.InitJson(Json), 'Parsing documento fallito');
    CheckDocument(Doc, Expected);
  finally
    Doc.Clear;
  end;
end;

procedure CheckList(const List: IDocList; const Expected: TJobRows);
var
  I: Integer;
  Item: IDocDict;
begin
  Require(List <> nil, 'Lista assente');
  Require(List.Len = Length(Expected), 'Lunghezza lista errata');
  for I := 0 to High(Expected) do
  begin
    // GetD restituisce un riferimento al contenuto della lista.
    // Non far sopravvivere Item alla lista o alle sue modifiche.
    Item := List.D[I];
    Require(Item <> nil, 'Dizionario assente');
    Require((Item.Len = 3) and (Item.I['Id'] = Expected[I].Id) and
      (Item.I['AmountCents'] = Expected[I].AmountCents) and
      (Item.U['LabelText'] = Expected[I].LabelText), 'Dizionario differente');
    Item := nil;
  end;
end;

procedure ParseScratch(var Actual: TJobRows; const Json: RawUtf8;
  var Scratch: RawUtf8);
begin
  // Buffer esclusivo, preallocato una volta. Ripristino dei byte INCLUSO
  // nella misura: il parser in-place puo' modificare il sorgente.
  Move(Pointer(Json)^, Pointer(Scratch)^, Length(Json) + 1);
  Require(DynArrayLoadJsonInPlace(Actual, Pointer(Scratch),
    TypeInfo(TJobRows), nil, nil, False) <> nil, 'Parsing in-place fallito');
end;

procedure Measure(const Mode: string; Count, Repetitions: Integer);
var
  Rows, Actual: TJobRows;
  Json, Original, Output, Scratch: RawUtf8;
  Doc: TDocVariantData;
  List: IDocList;
  I: Integer;
  Started, Elapsed, Bytes: QWord;
begin
  Rows := MakeRows(Count);
  Json := EncodeRows(Rows, 'writer');
  Original := Copy(Json, 1, Length(Json));
  VerifyTyped(Json, Rows);
  VerifyDocument(Json, Rows);
  Doc := Default(TDocVariantData);
  Bytes := 0;
  if Mode = 'parse-inplace' then
    SetLength(Scratch, Length(Json));
  try
    // Warm-up separato. Il rilascio dei risultati delle iterazioni
    // precedenti fa parte della misura, come in un servizio reale.
    if (Mode = 'concat') or (Mode = 'writer') or (Mode = 'rtti') or
      (Mode = 'jsonencode') then
      Output := EncodeRows(Rows, Mode)
    else if Mode = 'parse-rtti' then
      Require(DynArrayLoadJson(Actual, Json, TypeInfo(TJobRows), nil, False),
        'Warm-up RTTI fallito')
    else if Mode = 'parse-inplace' then
      ParseScratch(Actual, Json, Scratch)
    else if Mode = 'parse-list' then
      List := DocList(Json)
    else if Mode = 'parse-doc' then
      Require(Doc.InitJson(Json), 'Warm-up documento fallito')
    else
      raise Exception.Create('Modalita sconosciuta');
    Output := '';
    Actual := nil;
    List := nil;
    Doc.Clear;
    Started := SysUtils.GetTickCount64;
    for I := 1 to Repetitions do
    begin
      if Mode = 'parse-rtti' then
      begin
        Actual := nil;
        Require(DynArrayLoadJson(Actual, Json, TypeInfo(TJobRows), nil, False),
          'Parsing RTTI fallito');
        Require(Length(Actual) = Count, 'Numero record errato');
        Inc(Bytes, Length(Json));
      end
      else if Mode = 'parse-inplace' then
      begin
        Actual := nil;
        ParseScratch(Actual, Json, Scratch);
        Require(Length(Actual) = Count, 'Numero record errato');
        Inc(Bytes, Length(Json));
      end
      else if Mode = 'parse-list' then
      begin
        List := nil;
        List := DocList(Json);
        Require(List <> nil, 'Lista assente');
        Require(List.Len = Count, 'Lunghezza lista errata');
        Inc(Bytes, Length(Json));
      end
      else if Mode = 'parse-doc' then
      begin
        Doc.Clear;
        Require(Doc.InitJson(Json), 'Parsing documento fallito');
        Require(Doc.Count = Count, 'Numero documenti errato');
        Inc(Bytes, Length(Json));
      end
      else
      begin
        Output := EncodeRows(Rows, Mode);
        Inc(Bytes, Length(Output));
      end;
    end;
    Elapsed := SysUtils.GetTickCount64 - Started;
    // Controllo semantico completo dell'ultimo risultato fuori dal timer.
    // I test piccoli verificano ogni encoder con due decoder e Python.
    if (Mode = 'parse-rtti') or (Mode = 'parse-inplace') then
      CheckTyped(Actual, Rows)
    else if Mode = 'parse-list' then
      CheckList(List, Rows)
    else if Mode = 'parse-doc' then
      CheckDocument(Doc, Rows)
    else
    begin
      Require(IsValidJson(Output, True), 'JSON generato non valido');
      VerifyTyped(Output, Rows);
      VerifyDocument(Output, Rows);
    end;
    Require(Json = Original, 'Buffer sorgente modificato');
    WriteLn('RESULT mode=', Mode, ' rows=', Count, ' repetitions=', Repetitions,
      ' elapsed_ms=', Elapsed, ' bytes=', Bytes);
  finally
    List := nil;
    Doc.Clear;
  end;
end;

end.
