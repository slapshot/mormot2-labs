program Lab29CMonitoring;
{$mode delphi}{$H+}
uses
  cthreads, Classes, SysUtils, Variants, mormot.core.test, lab.native.runner,
  mormot.core.base, mormot.core.os, mormot.core.datetime,
  mormot.core.text, mormot.core.variants, mormot.core.perf;

type
  // Monitor borrowed, timer locale: mai InternalTimer condiviso tra thread.
  TMonitorWorker = class(TThread)
  private
    FMonitor: TSynMonitor;
    FCount: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(AMonitor: TSynMonitor; ACount: Integer);
  end;

  // Adapter didattico write-only: cattura snapshot sintetici del contratto
  // astratto SaveDB/LoadDB. Non e' un database, non prova il reload.
  TUsageCapture = class(TSynMonitorUsage)
  protected
    function SaveDB(ID: Integer; const Track: Variant;
      Gran: TSynMonitorUsageGranularity): Boolean; override;
    function LoadDB(ID: Integer; Gran: TSynMonitorUsageGranularity;
      out Track: Variant): Boolean; override;
  end;

procedure Require(B: Boolean; const Msg: string);
begin
  if not B then raise Exception.Create(Msg);
end;

function SampleDuration(I: Integer): QWord;
begin
  Result := (I mod 97) + 1;
end;

constructor TMonitorWorker.Create(AMonitor: TSynMonitor; ACount: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FMonitor := AMonitor;
  FCount := ACount;
end;

procedure TMonitorWorker.Execute;
var I: Integer;
begin
  for I := 1 to FCount do
  begin
    FMonitor.FromExternalMicroSeconds(SampleDuration(I));
    if I mod 17 = 0 then FMonitor.ProcessErrorNumber(500);
  end;
end;

function TUsageCapture.SaveDB(ID: Integer; const Track: Variant;
  Gran: TSynMonitorUsageGranularity): Boolean;
begin
  // Solo dati del fixture, nessun nome di macchina o dato reale.
  WriteLn('USAGE ', Ord(Gran), ' ', ID, ' ', VariantSaveJson(Track));
  Result := True;
end;

function TUsageCapture.LoadDB(ID: Integer; Gran: TSynMonitorUsageGranularity;
  out Track: Variant): Boolean;
begin
  Track := Null;
  Result := False; // archivio inizialmente vuoto
end;

procedure ExportMonitor(M: TSynMonitor);
begin
  // Snapshot coerente. Il lock non e' reentrant: nessuna chiamata
  // a ComputeDetailsJson o FromExternalMicroSeconds dentro questa sezione.
  M.Lock;
  try
    WriteLn('COUNT ', M.TaskCount);
    WriteLn('TOTAL_US ', M.TotalTime.MicroSec);
    WriteLn('MIN_US ', M.MinimalTime.MicroSec);
    WriteLn('MAX_US ', M.MaximalTime.MicroSec);
    WriteLn('AVG_US ', M.AverageTime.MicroSec);
    WriteLn('LAST_US ', M.LastTime.MicroSec);
    WriteLn('ERRORS ', M.Errors);
  finally M.UnLock end;
  WriteLn('DETAILS ', M.ComputeDetailsJson);
end;

procedure Measure(const Mode: string; N: Integer);
var M: TSynMonitor; I: Integer; S, D, Elapsed: QWord;
    Timer: TPrecisionTimer;
begin
  M := TSynMonitor.Create;
  try
    S := 0;
    Timer.Start;
    for I := 1 to N do
    begin
      D := SampleDuration(I);
      Inc(S, D);
      if Mode = 'monitor' then
      begin
        M.FromExternalMicroSeconds(D);
        if I mod 17 = 0 then M.ProcessErrorNumber(500);
      end;
    end;
    Elapsed := Timer.StopInMicroSec;
    WriteLn('ELAPSED_US ', Elapsed);
    WriteLn('CHECKSUM ', S);
    ExportMonitor(M);
  finally M.Free end;
end;

procedure Concurrent(N: Integer);
var M: TSynMonitor; W: array[0..3] of TMonitorWorker; I: Integer;
begin
  M := TSynMonitor.Create;
  FillChar(W, SizeOf(W), 0);
  try
    for I := 0 to High(W) do
    begin
      W[I] := TMonitorWorker.Create(M, N);
      W[I].Start;
    end;
    for I := 0 to High(W) do
    begin
      W[I].WaitFor;
      Require(W[I].FatalException = nil, 'Worker failed');
    end;
    ExportMonitor(M);
  finally
    for I := 0 to High(W) do W[I].Free;
    M.Free;
  end;
end;

procedure Usage;
var M: TSynMonitor; U: TUsageCapture; T: TTimeLog;
begin
  M := TSynMonitor.Create;
  try
    U := TUsageCapture.Create;
    try
      Require(U.Track(M, 'sample') >= 0, 'Track failed');
      // Due minuti della stessa ora, nessuna attesa di wall-clock.
      T := TimeLogFromDateTime(EncodeDate(2026, 1, 2) + EncodeTime(10, 3, 0, 0));
      M.FromExternalMicroSeconds(10);
      M.FromExternalMicroSeconds(20);
      Require(U.Modified(M, ['TaskCount'], T) > 0, 'First update failed');
      M.FromExternalMicroSeconds(30);
      Require(U.Modified(M, ['TaskCount'], T) > 0, 'Second update failed');
      T := TimeLogFromDateTime(EncodeDate(2026, 1, 2) + EncodeTime(10, 5, 0, 0));
      M.FromExternalMicroSeconds(40);
      M.FromExternalMicroSeconds(50);
      Require(U.Modified(M, ['TaskCount'], T) > 0, 'Third update failed');
    finally U.Free end; // salva prima di liberare l'istanza borrowed M
  finally M.Free end;
end;

procedure SystemProbe;
var U: TSystemUse; D: TSystemUseData; B: array of Byte;
    Timer: TPrecisionTimer; I: Integer; S: QWord; Command: string;
begin
  U := TSystemUse.Create(4);
  try
    U.OnTimerExecute(nil);
    // Il backend POSIX del pin ha PerProcess/Start stub false.
    // Non confondere zero campioni con CPU/RAM a zero.
    WriteLn('NATIVE_AVAILABLE ', Ord(U.Data(D)));
    WriteLn('NATIVE_HISTORY ', Length(U.HistoryData));
    WriteLn('READY BEFORE'); Flush(Output);
    ReadLn(Command);
    Require(Command = 'work', 'Expected work');
    SetLength(B, 32*1024*1024);
    for I := 0 to High(B) do B[I] := Byte(I and 255);
    S := 0;
    Timer.Start;
    for I := 0 to High(B) do Inc(S, B[I]);
    WriteLn('WORK_US ', Timer.StopInMicroSec);
    WriteLn('CHECKSUM ', S);
    WriteLn('READY AFTER'); Flush(Output);
    ReadLn(Command);
    Require(Command = 'close', 'Expected close');
    Require(Length(B) = 32*1024*1024, 'Buffer lifetime');
  finally U.Free end;
end;

type
  TMonitoringTests=class(TSynTestCase)
  published
    procedure Counters;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Monitoring;
  end;
procedure TMonitoringTests.Counters;
var M:TSynMonitor;
begin
  M:=TSynMonitor.Create;
  try
    M.FromExternalMicroSeconds(10);
    M.FromExternalMicroSeconds(20);
    M.FromExternalMicroSeconds(30);
    M.ProcessErrorNumber(500);
    Check(M.TaskCount=3,'Task count');
    Check(M.TotalTime.MicroSec=60,'Total duration');
    Check(M.MinimalTime.MicroSec=10,'Minimum duration');
    Check(M.MaximalTime.MicroSec=30,'Maximum duration');
    Check(M.Errors=1,'Error count');
  finally M.Free end;
end;
procedure TLabSuite.Monitoring;
begin AddCase(TMonitoringTests) end;
var N: Integer; Mode: string;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 29C - monitoring'); Exit end;
  ExitCode := 2;
  if (ParamCount = 2) and TryStrToInt(ParamStr(2), N) and
     (N >= 1) and (N <= 1000000) then
  begin
    Mode := ParamStr(1);
    try
      if (Mode = 'off') or (Mode = 'monitor') then Measure(Mode, N)
      else if Mode = 'concurrent' then Concurrent(N)
      else if (Mode = 'usage') and (N = 1) then Usage
      else if (Mode = 'system') and (N = 1) then SystemProbe
      else Halt(2);
      WriteLn('PASS Lab 29C');
      ExitCode := 0;
    except on E: Exception do
      begin WriteLn(StdErr, 'FAIL Lab 29C: ', E.Message); ExitCode := 1 end;
    end;
  end;
end.
