program Lab29B2LogOperations;

{$mode delphi}{$H+}

uses
  cthreads, Classes, SysUtils, mormot.core.test, lab.native.runner,
  mormot.core.base, mormot.core.buffers, mormot.core.log, mormot.core.perf;

type
  // Worker owned dal main; nessun accesso concorrente ai suoi campi.
  TProfileWorker = class(TThread)
  private
    FCount: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(ACount: Integer);
  end;

procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

procedure InnerWork(Producer, Seq: Integer);
var Scope: ISynLog;
begin
  TSynLog.EnterLocal(Scope, 'LAB29B2_INNER=%:%', [Producer, Seq]);
  TSynLog.Add.Log(sllInfo, 'LAB29B2_INFO=%:%', [Producer, Seq]);
end;

procedure OuterWork(Producer, Seq: Integer);
var Scope: ISynLog;
begin
  TSynLog.EnterLocal(Scope, 'LAB29B2_OUTER=%:%', [Producer, Seq]);
  InnerWork(Producer, Seq);
  TSynLog.Add.Log(sllWarning, 'LAB29B2_WARN=%:%', [Producer, Seq]);
end;

constructor TProfileWorker.Create(ACount: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FCount := ACount;
end;

procedure TProfileWorker.Execute;
var I: Integer;
begin
  try
    for I := 1 to FCount do
      OuterWork(2, I);
  finally
    // Scope gia' finalizzati; restituire lo slot dal thread proprietario.
    TSynLog.NotifyThreadEnded;
  end;
end;

procedure Configure(const Mode: string);
begin
  with TSynLog.Family do
  begin
    DestinationPath := GetCurrentDir;
    CustomFileName := 'lab29b2-native';
    IncludeComputerNameInFileName := False;
    IncludeUserNameInFileName := False;
    FileExistsAction := acOverwrite;
    PerThreadLog := ptIdentifiedInOneFile;
    HighResolutionTimestamp := True;
    BufferSize := 8192;
    RotateFileCount := 0;
    RotateFileDailyAtHour := -1;
    AutoFlushTimeOut := 0;
    EchoToConsole := [];
    LevelStackTrace := [];
    LevelSysInfo := [];
    OnArchive := nil;
    Level := [sllInfo];
    if Mode = 'profile' then
      Level := [sllInfo, sllWarning, sllEnter, sllLeave]
    else if Mode = 'rotate' then
    begin
      // Solo in questo processo isolato: niente compressione, niente
      // archivio esterno. Retention di tre file incluso quello corrente.
      LogCompressAlgo := nil;
      PerThreadLog := ptMergedInOneFile;
      HighResolutionTimestamp := False;
      RotateFileCount := 3;
      RotateFileSizeKB := 16;
    end
    else if Mode = 'auto' then
      AutoFlushTimeOut := 1;
  end;
end;

procedure Profile(N: Integer; Test:TSynTestCase=nil);
var W: TProfileWorker; L: TSynLog; F: TSynLogFile;
    I, Index: Integer; P: TSynLogFileProc; Timer: TPrecisionTimer;
    ParseUS, SortUS: QWord; FileName: TFileName; Marker: string;
  procedure Verify(Condition:Boolean;const Msg:string);
  begin
    if Test<>nil then Test.Check(Condition,Msg);
    if not Condition then raise Exception.Create(Msg);
  end;
begin
  L := TSynLog.Add; // borrowed
  // Due contesti distinti, volutamente non sovrapposti: prima verifichiamo
  // la semantica di profilazione. Il join non entra nel timer del parser.
  for I := 1 to N do OuterWork(1, I);
  W := TProfileWorker.Create(N);
  try
    W.Start;
    W.WaitFor;
    Verify(W.FatalException = nil, 'Profile worker failed');
  finally W.Free end;
  L.Flush(False);
  FileName := L.FileName;
  L.CloseLogFile;

  // Mapping soltanto di un file chiuso, non durante rotazione o scrittura.
  Timer.Start;
  F := TSynLogFile.Create(FileName);
  ParseUS := Timer.StopInMicroSec;
  try
    Verify(F.LogProcCount = 4*N, 'Profile count mismatch');
    Verify(Length(F.EventThread) > 0, 'Thread map unavailable');
    WriteLn('PARSE_US ', ParseUS);
    WriteLn('ENTER_COUNT ', F.EventCount([sllEnter]));
    WriteLn('LEAVE_COUNT ', F.EventCount([sllLeave]));
    WriteLn('INFO_COUNT ', F.EventCount([sllInfo]));
    WriteLn('WARN_COUNT ', F.EventCount([sllWarning]));
    WriteLn('PROC_COUNT ', F.LogProcCount);
    Timer.Start;
    F.LogProcSort(soByTime);
    SortUS := Timer.StopInMicroSec;
    WriteLn('SORT_US ', SortUS);
    for I := 0 to F.LogProcCount-1 do
    begin
      P := F.LogProc^[I];
      Index := P.Index;
      Verify((Index >= 0) and (Index < F.Count), 'Invalid profile index');
      Verify(F.EventLevel[Index] = sllEnter, 'Profile index not Enter');
      Marker := Trim(string(F.EventText[Index]));
      // Non esportare testo arbitrario, header, nomi thread o percorsi.
      Verify((Pos('LAB29B2_OUTER=', Marker) = 1) or
              (Pos('LAB29B2_INNER=', Marker) = 1), 'Unknown scope');
      WriteLn('PROFILE ', Marker, ' ', F.EventThread[Index], ' ',
        P.Time, ' ', P.ProperTime);
    end;
  finally F.Free end;
end;

procedure Rotate(N: Integer);
var I: Integer; L: TSynLog; Payload: RawUtf8; Timer: TPrecisionTimer;
begin
  L := TSynLog.Add;
  Payload := RawUtf8(StringOfChar('x', 512));
  Timer.Start;
  for I := 1 to N do
    L.Log(sllInfo, 'LAB29B2_ROTATE=%:%', [I, Payload]);
  L.Flush(False);
  L.CloseLogFile;
  WriteLn('ROTATE_US ', Timer.StopInMicroSec);
  WriteLn('ATTEMPTED ', N);
end;

procedure IdleFlush;
var L: TSynLog; Command: string;
begin
  L := TSynLog.Add;
  // Seed esplicitamente visibile. Il marker successivo e' piccolo:
  // non dovrebbe saturare il buffer appena svuotato.
  L.Log(sllInfo, 'LAB29B2_SEED');
  L.Flush(False);
  L.Log(sllInfo, 'LAB29B2_TAIL');
  WriteLn('READY Lab 29B2'); Flush(Output);
  // Il supervisore osserva il file mentre siamo ancora vivi e inattivi.
  // Non emettere altri log e non invocare flush durante questa attesa.
  ReadLn(Command);
  Require(Command = 'close', 'Unexpected supervisor command');
  L.Flush(False);
  L.CloseLogFile;
end;

type
  TLogOperationTests=class(TSynTestCase)
  published
    procedure ProfileScopes;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure LogOperations;
  end;
procedure TLogOperationTests.ProfileScopes;
begin
  Configure('profile');
  Profile(4,Self);
end;
procedure TLabSuite.LogOperations;
begin AddCase(TLogOperationTests) end;
function Run: Integer;
var N: Integer; Mode: string;
begin
  Result := 2;
  if ParamCount <> 2 then Exit;
  Mode := ParamStr(1);
  if not TryStrToInt(ParamStr(2), N) then Exit;
  if ((Mode = 'profile') and ((N < 1) or (N > 2000))) or
     ((Mode = 'rotate') and ((N < 400) or (N > 5000))) or
     (((Mode = 'auto') or (Mode = 'manual')) and (N <> 1)) then Exit;
  if (Mode <> 'profile') and (Mode <> 'rotate') and
     (Mode <> 'auto') and (Mode <> 'manual') then Exit;
  try
    Configure(Mode);
    if Mode = 'profile' then Profile(N)
    else if Mode = 'rotate' then Rotate(N)
    else IdleFlush;
    WriteLn('PASS Lab 29B2');
    Result := 0;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'FAIL Lab 29B2: ', E.Message);
      Result := 1;
    end;
  end;
end;

begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 29B2 - log operations')
  else ExitCode:=Run;
end.
