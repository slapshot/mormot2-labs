program Lab36OpenApi;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.base, mormot.core.os, mormot.core.perf,
  mormot.net.sock, mormot.net.client, mormot.net.openapi;

procedure Require(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg) end;

procedure Generate(Reps: Integer);
var Parser: TOpenApiParser; I: Integer; T: TPrecisionTimer; Source: RawUtf8;
begin
  T.Start;
  for I := 1 to Reps do
  begin
    Parser := TOpenApiParser.Create('Lab36', OPENAPI_CONCISE);
    try
      Parser.ParseFile('fixture.json');
      Require(Parser.Version = oav3, 'OpenAPI version');
      Require(Length(Parser.Operations) = 1, 'Operation count');
      Source := Parser.GenerateClientUnit;
      Require(Length(Source) > 0, 'Empty generated code');
      if I = Reps then Parser.ExportToDirectory('.');
    finally Parser.Free end;
  end;
  WriteLn('GENERATE_US ', T.StopInMicroSec);
  WriteLn('SOURCE_BYTES ', Length(Source));
end;

procedure Request(Port, N: Integer; const Mode: string);
var C: THttpClientSocket; I, Status, Expected: Integer;
    Path: RawUtf8; Total: Int64; T: TPrecisionTimer;
begin
  if Mode = 'get' then begin Path := '/v1/sample'; Expected := 200 end
  else if Mode = 'missing' then begin Path := '/v1/missing'; Expected := 404 end
  else if Mode = 'redirect' then begin Path := '/v1/redirect'; Expected := 302 end
  else raise Exception.Create('Mode');
  Total := 0;
  T.Start;
  for I := 1 to N do
  begin
    C := THttpClientSocket.Open('127.0.0.1', RawUtf8(IntToStr(Port)),
      nlTcp, 5000, False, nil, nil);
    try
      C.RedirectMax := 0;
      // AsRetry=True evita replay implicito; il Lab37 studia policy esplicite.
      Status := C.Request(Path, 'GET', 0, '', '', '', True);
      Require(Status = Expected, 'HTTP status ' + IntToStr(Status));
      if Status = 200 then
        Require(C.Content = '{"id":7,"name":"fixture"}', 'Unexpected DTO body');
      Inc(Total, Length(C.Content));
    finally C.Free end;
  end;
  WriteLn('REQUEST_US ', T.StopInMicroSec);
  WriteLn('STATUS ', Expected);
  WriteLn('COUNT ', N);
  WriteLn('BYTES ', Total);
end;

var Port, N: Integer; Mode: string;
begin
  ExitCode := 2;
  try
    if (ParamCount = 2) and (ParamStr(1) = 'generate') and
       TryStrToInt(ParamStr(2), N) and (N >= 1) and (N <= 100) then
      Generate(N)
    else if (ParamCount = 3) and TryStrToInt(ParamStr(2), Port) and
      TryStrToInt(ParamStr(3), N) and (Port >= 1024) and (Port <= 65535) and
      (N >= 1) and (N <= 1000) then
    begin Mode := ParamStr(1); Request(Port, N, Mode) end
    else Halt(2);
    WriteLn('PASS Lab 36'); ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode := 1 end;
  end;
end.
