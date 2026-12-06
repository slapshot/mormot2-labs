program Lab29B3LogCrash;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.base, mormot.core.log, mormot.core.perf;

const SeedCount = 8;
type
  TCrashMode = (cmGraceful, cmBufferedSmall, cmBufferedLarge,
    cmManual, cmForced, cmAutoEarly, cmAutoIdle);

function ParseMode(const S: string; out Mode: TCrashMode): Boolean;
begin
  Result := True;
  if S = 'graceful' then Mode := cmGraceful
  else if S = 'buffered-small' then Mode := cmBufferedSmall
  else if S = 'buffered-large' then Mode := cmBufferedLarge
  else if S = 'manual' then Mode := cmManual
  else if S = 'forced' then Mode := cmForced
  else if S = 'auto-early' then Mode := cmAutoEarly
  else if S = 'auto-idle' then Mode := cmAutoIdle
  else Result := False;
end;

procedure Run(Mode: TCrashMode);
var
  L: TSynLog;
  I, TailCount: Integer;
  Payload: RawUtf8;
  Command: string;
  Timer: TPrecisionTimer;
  EmitUS, FlushUS: QWord;
begin
  // Solo il processo sintetico in directory temporanea: niente retention.
  with TSynLog.Family do
  begin
    DestinationPath := GetCurrentDir;
    CustomFileName := 'lab29b3-native';
    IncludeComputerNameInFileName := False;
    IncludeUserNameInFileName := False;
    FileExistsAction := acOverwrite;
    PerThreadLog := ptIdentifiedInOneFile;
    BufferSize := 8192;
    RotateFileCount := 0;
    AutoFlushTimeOut := 0;
    if Mode in [cmAutoEarly, cmAutoIdle] then AutoFlushTimeOut := 1;
    EchoToConsole := [];
    LevelStackTrace := [];
    LevelSysInfo := [];
    Level := [sllInfo];
  end;
  L := TSynLog.Add; // borrowed, mai Free
  if L = nil then raise Exception.Create('Logger unavailable');
  Payload := RawUtf8(StringOfChar('x', 64));
  if Mode = cmBufferedLarge then TailCount := 512 else TailCount := 32;
  // Checkpoint verificato dal supervisore sul file, non dal solo ritorno Flush.
  for I := 1 to SeedCount do
    L.Log(sllInfo, 'LAB29B3_EVENT=%:%', [I, Payload]);
  L.Flush(False);
  Timer.Start;
  for I := SeedCount + 1 to SeedCount + TailCount do
    L.Log(sllInfo, 'LAB29B3_EVENT=%:%', [I, Payload]);
  EmitUS := Timer.StopInMicroSec;
  FlushUS := 0;
  if Mode in [cmManual, cmForced] then
  begin
    Timer.Start;
    L.Flush(Mode = cmForced); // una volta per lotto; nessun ACK di durabilita'
    FlushUS := Timer.StopInMicroSec;
  end;
  // ACK sul canale di controllo: tutte le chiamate Log sono ritornate.
  // Non prova che ciascuna riga sia stata scritta o resa durevole.
  WriteLn('ACK ', SeedCount + TailCount);
  WriteLn('EMIT_US ', EmitUS);
  WriteLn('EXPLICIT_FLUSH_US ', FlushUS);
  WriteLn('READY Lab 29B3');
  Flush(Output);
  // Il runner mantiene stdin aperto. Nessun altro log durante l'attesa.
  ReadLn(Command);
  if (Mode <> cmGraceful) or (Command <> 'close') then
    raise Exception.Create('Unexpected supervisor command');
  L.CloseLogFile;
  WriteLn('PASS Lab 29B3');
end;

var Mode: TCrashMode;
begin
  ExitCode := 2;
  if (ParamCount = 1) and ParseMode(ParamStr(1), Mode) then
    try
      Run(Mode);
      ExitCode := 0;
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'FAIL Lab 29B3');
        ExitCode := 1;
      end;
    end;
end.
