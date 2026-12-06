program lab29logging;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, SyncObjs,
  mormot.core.base, mormot.core.log, mormot.core.perf,
  lab.logging.workload, mormot.core.test, lab.native.runner;

type
  TLoggingTests = class(TSynTestCase)
  published
    procedure WorkerLifecycle;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Logging;
  end;
procedure TLoggingTests.WorkerLifecycle;
var Gate, Ready, Done: TEvent; Worker: TLogWorker;
begin
  Gate:=nil; Ready:=nil; Done:=nil; Worker:=nil;
  try
    Gate:=TEvent.Create(nil,True,False,'');
    Ready:=TEvent.Create(nil,True,False,'');
    Done:=TEvent.Create(nil,True,False,'');
    Worker:=TLogWorker.Create(1,37,lmOff,Gate,Ready,Done);
    Worker.Start;
    if not Check(Ready.WaitFor(5000)=wrSignaled,'Ready') then Exit;
    Gate.SetEvent;
    if not Check(Done.WaitFor(5000)=wrSignaled,'Done') then Exit;
    Worker.WaitFor;
    Check(Worker.FatalException=nil,'Worker did not fail');
    Check(Worker.Completed=37,'All operations completed');
  finally
    if Worker<>nil then begin Worker.Terminate; Gate.SetEvent; Worker.Free end;
    Done.Free; Ready.Free; Gate.Free;
  end;
end;
procedure TLabSuite.Logging;
begin AddCase(TLoggingTests) end;
var
  Workers: array of TLogWorker;
  Ready, Finished: array of TEvent;
  Gate: TEvent;
  Mode: TLogMode;
  N, PerWorker, I, Done: Integer;
  Timer, TotalTimer: TPrecisionTimer;
  StartupUS, WorkUS, JoinUS, FlushUS, TotalUS: QWord;
  L: TSynLog;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 29 - logging worker'); Exit end;
  if ParamCount <> 3 then
    Halt(2);
  if ParamStr(1) = 'off' then Mode := lmOff
  else if ParamStr(1) = 'filtered' then Mode := lmFiltered
  else if ParamStr(1) = 'buffered' then Mode := lmBuffered
  else if ParamStr(1) = 'forced' then Mode := lmForced
  else Halt(2);
  if not TryStrToInt(ParamStr(2), N) or
     not TryStrToInt(ParamStr(3), PerWorker) or
     (N < 1) or (N > 16) or (PerWorker < 1) or (PerWorker > 100000) then
    Halt(2);

  // Directory corrente dedicata ed effimera, fornita dal runner.
  // Il formato nativo contiene metadati host/user: non esportare i .log.
  with TSynLog.Family do
  begin
    DestinationPath := GetCurrentDir;
    CustomFileName := 'lab29-native';
    IncludeComputerNameInFileName := False;
    IncludeUserNameInFileName := False;
    FileExistsAction := acOverwrite;
    PerThreadLog := ptIdentifiedInOneFile;
    BufferSize := 8192;
    RotateFileCount := 0;
    AutoFlushTimeOut := 0;
    EchoToConsole := [];
    LevelStackTrace := [];
    LevelSysInfo := [];
    Level := [sllInfo];
  end;

  // Inizializzare il logger condiviso prima di avviare i produttori.
  L := nil;
  if Mode <> lmOff then
  begin
    L := TSynLog.Add;
    if L = nil then
      raise Exception.Create('Logger unavailable');
  end;

  SetLength(Workers, N);
  SetLength(Ready, N);
  SetLength(Finished, N);
  Gate := nil;
  try
    // Eventi manual-reset: nessun polling, nessun segnale perso se il
    // produttore termina prima che il main entri nella sua WaitFor.
    Gate := TEvent.Create(nil, True, False, '');
    for I := 0 to N - 1 do
    begin
      Ready[I] := TEvent.Create(nil, True, False, '');
      Finished[I] := TEvent.Create(nil, True, False, '');
      Workers[I] := TLogWorker.Create(I + 1, PerWorker, Mode,
        Gate, Ready[I], Finished[I]);
    end;
    TotalTimer.Start;
    Timer.Start;
    for I := 0 to N - 1 do
      Workers[I].Start;
    for I := 0 to N - 1 do
      if Ready[I].WaitFor(High(Cardinal)) <> wrSignaled then
        raise Exception.Create('Ready wait failed');
    StartupUS := Timer.StopInMicroSec;

    // Misura wall-clock dal rilascio della barriera alla fine dei cicli,
    // inclusi scheduling e segnalazione, NON il join della RTL.
    Timer.Start;
    Gate.SetEvent;
    for I := 0 to N - 1 do
      if Finished[I].WaitFor(High(Cardinal)) <> wrSignaled then
        raise Exception.Create('Completion wait failed');
    WorkUS := Timer.StopInMicroSec;

    Timer.Start;
    for I := 0 to N - 1 do
      Workers[I].WaitFor;
    JoinUS := Timer.StopInMicroSec;
    Done := 0;
    for I := 0 to N - 1 do
    begin
      if Workers[I].FatalException <> nil then
        raise Exception.Create('Worker failed');
      Inc(Done, Workers[I].Completed);
    end;
    if Done <> N * PerWorker then
      raise Exception.Create('Incomplete workload');

    Timer.Start;
    if L <> nil then
    begin
      L.Flush(False);
      L.CloseLogFile;
    end;
    FlushUS := Timer.StopInMicroSec;
    TotalUS := TotalTimer.StopInMicroSec;
    WriteLn('ATTEMPTED ', Done);
    WriteLn('STARTUP_US ', StartupUS);
    WriteLn('WORKLOAD_US ', WorkUS);
    WriteLn('JOIN_US ', JoinUS);
    WriteLn('FINAL_FLUSH_US ', FlushUS);
    WriteLn('TOTAL_US ', TotalUS);
    for I := 0 to N - 1 do
      WriteLn('WORKER_US_', I + 1, ' ', Workers[I].WorkUS);
  finally
    // Anche su errore, non lasciare worker bloccati sulla barriera.
    for I := 0 to High(Workers) do
      if Workers[I] <> nil then
        Workers[I].Terminate;
    if Gate <> nil then
      Gate.SetEvent;
    // Gli eventi rimangono validi fino al completamento di tutti i thread.
    for I := 0 to High(Workers) do
      Workers[I].Free;
    for I := 0 to High(Ready) do
    begin
      Ready[I].Free;
      Finished[I].Free;
    end;
    Gate.Free;
  end;
  WriteLn('PASS Lab 29');
end.
