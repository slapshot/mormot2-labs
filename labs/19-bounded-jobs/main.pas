program Lab19BoundedJobs;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils,
  mormot.core.test,
  lab.native.runner,
  mormot.core.base,
  mormot.core.threads,
  mormot.net.http,
  mormot.net.server,
  mormot.net.async,
  lab.jobs.kernel,
  lab.jobs.pool;

type
  THealthController = class
    function Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
  end;

function THealthController.Handle(Ctxt: THttpServerRequestAbstract): Cardinal;
begin
  if Ctxt.Url <> '/health' then
    Exit(404);
  if Ctxt.Method <> 'GET' then
  begin
    Ctxt.OutCustomHeaders := 'Allow: GET';
    Exit(405);
  end;
  Ctxt.OutContentType := 'application/json';
  Ctxt.OutCustomHeaders := 'Cache-Control: no-store';
  Ctxt.OutContent := '{"status":"ok"}';
  Result := 200;
end;

procedure Require(Condition: Boolean; const Msg: string);
begin
  if not Condition then
    raise Exception.Create(Msg);
end;

type
  TWorkTests = class(TSynTestCase)
  private
    procedure Require(Condition: Boolean; const Msg: string);
  published
    procedure Lifecycle;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TWorkTests.Require(Condition: Boolean; const Msg: string);
begin
  if not Check(Condition,Msg) then raise Exception.Create(Msg);
end;

procedure TWorkTests.Lifecycle;
var
  Batch: TBoundedBatch;
  S: TJobStats;
  I: Integer;
  DuplicateRejected: Boolean;
begin
  // Gate chiuso: la saturazione non dipende dalla velocita' della CPU.
  Batch := TBoundedBatch.Create(2, 4, 8, 100, True, False);
  try
    for I := 0 to 3 do
      Require(Batch.TrySubmit(I, I = 1), 'Ammissione inattesa');
    for I := 4 to 7 do
      Require(not Batch.TrySubmit(I), 'Limite superato');
    S := Batch.Stats;
    Require((S.Outstanding = 4) and (S.Peak = 4) and (S.Rejected = 4),
      'Contabilita saturazione errata');
    Require(not Batch.WaitForAll(0), 'Attesa ha ignorato task pendenti');
    DuplicateRejected := False;
    try
      Batch.TrySubmit(0);
    except
      on E: Exception do
        DuplicateRejected := True;
    end;
    Require(DuplicateRejected, 'Doppia ammissione');
    Batch.OpenGate;
    Require(Batch.WaitForAll(10000), 'Timeout drain');
    S := Batch.Stats;
    Require((S.Completed = 3) and (S.Failed = 1) and (S.Released = 4) and
      (S.Outstanding = 0) and (S.Aborted = 0), 'Esito task errato');
    Require(Batch.StateOf(1) = jsFailed, 'Errore non registrato');
    for I := 4 to 7 do
    begin
      Require(Batch.TrySubmit(I), 'Capacita non recuperata');
      Require(Batch.WaitForAll(10000), 'Timeout riuso');
    end;
    S := Batch.Stats;
    Require((S.Accepted = 8) and (S.Completed = 7) and (S.Failed = 1) and
      (S.Released = 8) and (S.Outstanding = 0), 'Contabilita finale errata');
    for I := 0 to 7 do
      if I <> 1 then
        Require(Batch.StateOf(I) = jsCompleted, 'Job perso');
  finally
    Batch.Free;
  end;
end;

procedure TLabSuite.Behaviors;
begin AddCase(TWorkTests) end;

procedure ExecuteBatch(const Mode, Profile: string; Workers, Capacity, Jobs,
  Iterations: Integer);
var
  StaticBatch: TStaticBatch;
  DynamicBatch: TBoundedBatch;
  Parallel: TSynParallelProcess;
  S: TJobStats;
  Started, Elapsed, Checksum: QWord;
  I: Integer;
  Skew: Boolean;
begin
  S := Default(TJobStats);
  Skew := Profile = 'skew';
  if Mode = 'static' then
  begin
    StaticBatch := TStaticBatch.Create(Jobs, Iterations, Skew);
    try
      // Stesso budget di thread di calcolo: il chiamante partecipa.
      Parallel := TSynParallelProcess.Create(Workers - 1, 'lab19-static');
      try
        Started := SysUtils.GetTickCount64;
        Parallel.ParallelRunAndWait(StaticBatch.ComputeRange, Jobs);
        Elapsed := SysUtils.GetTickCount64 - Started;
        Checksum := StaticBatch.Checksum;
        S.Completed := Jobs;
      finally
        Parallel.Free;
      end;
    finally
      StaticBatch.Free;
    end;
  end
  else
  begin
    DynamicBatch := TBoundedBatch.Create(Workers, Capacity, Jobs, Iterations, Skew);
    try
      Started := SysUtils.GetTickCount64;
      for I := 0 to Jobs - 1 do
        while not DynamicBatch.TrySubmit(I) do
        begin
          // Solo il produttore batch aspetta; mai un handler HTTP.
          if SysUtils.GetTickCount64 - Started > 120000 then
            raise Exception.Create('Deadline ammissione superata');
          Sleep(1);
        end;
      Require(DynamicBatch.WaitForAll(120000), 'Timeout drain');
      Elapsed := SysUtils.GetTickCount64 - Started;
      S := DynamicBatch.Stats;
      Require((S.Accepted = Jobs) and (S.Completed = Jobs) and
        (S.Released = Jobs) and (S.Failed = 0) and (S.Aborted = 0) and
        (S.Outstanding = 0) and (S.Peak <= Capacity), 'Batch incompleto');
      Checksum := DynamicBatch.Checksum;
    finally
      DynamicBatch.Free;
    end;
  end;
  WriteLn('RESULT mode=', Mode, ' profile=', Profile, ' workers=', Workers,
    ' capacity=', Capacity, ' jobs=', Jobs, ' iterations=', Iterations,
    ' elapsed_ms=', Elapsed, ' checksum=', Checksum,
    ' completed=', S.Completed, ' failed=', S.Failed, ' aborted=', S.Aborted,
    ' peak=', S.Peak, ' rejected=', S.Rejected,
    ' queue_wait_total_ms=', S.QueueWaitTotalMs,
    ' queue_wait_max_ms=', S.QueueWaitMaxMs);
  Flush(Output);
end;

function Usage: Integer;
begin
  WriteLn('Uso: 19-bounded-jobs [static|dynamic worker capacita job iterazioni uniform|skew porta]');
  Result := 2;
end;

function Run: Integer;
var
  Mode, Profile, Command: string;
  Workers, Capacity, Jobs, Iterations, Port: Integer;
  Controller: THealthController;
  Http: THttpAsyncServer;
begin
  if ParamCount <> 7 then
    Exit(Usage);
  Mode := ParamStr(1);
  Profile := ParamStr(6);
  if ((Mode <> 'static') and (Mode <> 'dynamic')) or
     ((Profile <> 'uniform') and (Profile <> 'skew')) then
    Exit(Usage);
  if not TryStrToInt(ParamStr(2), Workers) or
     not TryStrToInt(ParamStr(3), Capacity) or
     not TryStrToInt(ParamStr(4), Jobs) or
     not TryStrToInt(ParamStr(5), Iterations) or
     not TryStrToInt(ParamStr(7), Port) then
    Exit(Usage);
  if (Workers < 1) or (Workers > 16) or (Capacity < Workers) or
     (Capacity > 256) or (Jobs < Workers) or (Jobs > 1024) or
     (Iterations < 1) or (Iterations > 1000000) or
     (Port < 0) or ((Port > 0) and (Port < 1024)) or (Port > 65535) then
    Exit(Usage);
  if Port = 0 then
    ExecuteBatch(Mode, Profile, Workers, Capacity, Jobs, Iterations)
  else
  begin
    Controller := THealthController.Create;
    try
      Http := THttpAsyncServer.Create(RawUtf8('127.0.0.1:' + IntToStr(Port)),
        nil, nil, 'lab19-http', 4, 30000, [hsoThreadSmooting]);
      try
        Http.MaximumAllowedContentLength := 4096;
        Http.OnRequest := Controller.Handle;
        Http.WaitStarted(10);
        WriteLn('READY lab19 127.0.0.1:', Port);
        Flush(Output);
        ReadLn(Command);
        Require(Command = 'run', 'Comando non valido');
        ExecuteBatch(Mode, Profile, Workers, Capacity, Jobs, Iterations);
        ReadLn(Command);
      finally
        Http.Free;
      end;
    finally
      Controller.Free;
    end;
  end;
  Result := 0;
end;

begin
  if ParamCount = 0 then
    RunNativeSuite(TLabSuite, 'Lab 19 - native regression')
  else ExitCode := Run;
end.
