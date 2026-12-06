program Lab28LinuxLifecycle;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,BaseUnix,mormot.core.test,lab.native.runner,mormot.core.base,mormot.core.os,mormot.net.server,
  lab.lifecycle.gate,lab.lifecycle.http;
const
  DrainBudgetMs=5000;
procedure Require(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
procedure LocalTest(Test:TSynTestCase);
var G:TDrainGate; S:TDrainSnapshot;
  procedure Verify(Condition:Boolean;const Msg:string);
  begin
    if Test<>nil then Test.Check(Condition,Msg);
    if not Condition then raise Exception.Create(Msg);
  end;
begin
  G:=TDrainGate.Create;
  try
    Verify(G.TryEnter and G.TryEnter,'Admission failed');
    Verify(not G.TryEnter,'Capacity exceeded');
    G.BeginDrain; G.BeginDrain;
    Verify(not G.TryEnter,'Admission after drain');
    G.Finish; G.ResponseCompleted;
    G.Finish; G.ResponseCompleted;
    S:=G.Snapshot;
    Verify(S.Draining and (S.Accepted=2) and (S.Finished=2) and
      (S.Responses=2) and (S.Rejected=2),'Invalid lifecycle state');
  finally G.Free end;
  WriteLn('LOCAL_OK');
end;
type
  TLifecycleTests=class(TSynTestCase)
  published
    procedure Drain;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Lifecycle;
  end;
procedure TLifecycleTests.Drain;
begin LocalTest(Self) end;
procedure TLabSuite.Lifecycle;
begin AddCase(TLifecycleTests) end;
procedure Serve(Port,WorkMs:Integer);
var G:TDrainGate; C:TLifecycleHttp; H:THttpServer;
    S:TDrainSnapshot; Deadline,StartUs,DrainUs,StopUs:Int64;
    StopSignal:Integer; Drained:Boolean;
begin
  // mORMot2 gestisce il segnale; niente log, Free o lock in un signal handler
  // applicativo. Installarlo prima di avviare i thread del trasporto.
  SynDaemonIntercept;
  G:=TDrainGate.Create;
  try
    C:=TLifecycleHttp.Create(G,WorkMs);
    try
      H:=THttpServer.Create(RawUtf8('127.0.0.1:'+IntToStr(Port)),
        nil,nil,'lab28',4,0);
      try
        H.OnRequest:=C.Handle;
        H.OnAfterResponse:=C.AfterResponse;
        H.WaitStarted(5);
        WriteLn('READY Lab 28'); Flush(Output);
        // Nessuna dipendenza da stdin o TTY. Futex quando disponibile,
        // altrimenti attesa breve; sempre ricontrollare il flag al risveglio.
        while SynDaemonTerminated=0 do
          if Assigned(OsWaitOnValue) then
            OsWaitOnValue(PCardinal(@SynDaemonTerminated),0,100)
          else Sleep(10);
        StopSignal:=SynDaemonTerminated;
        QueryPerformanceMicroSeconds(StartUs);
        G.BeginDrain;
        WriteLn('DRAINING ',StopSignal); Flush(Output);
        Deadline:=mormot.core.os.GetTickCount64+DrainBudgetMs;
        repeat
          S:=G.Snapshot;
          Drained:=(S.Accepted=S.Finished) and (S.Accepted=S.Responses);
          if Drained then Break;
          Sleep(5);
        until mormot.core.os.GetTickCount64>=Deadline;
        QueryPerformanceMicroSeconds(DrainUs);
        // Solo ora arrestiamo il trasporto: Destroy puo' troncare risposte.
        // Budget del drain != limite hard di Destroy; systemd supervisiona.
        H.Shutdown;
      finally H.Free end;
      QueryPerformanceMicroSeconds(StopUs);
      S:=G.Snapshot;
      WriteLn('ACCEPTED ',S.Accepted);
      WriteLn('FINISHED ',S.Finished);
      WriteLn('RESPONSES ',S.Responses);
      WriteLn('REJECTED ',S.Rejected);
      WriteLn('DRAIN_US ',DrainUs-StartUs);
      WriteLn('STOP_US ',StopUs-StartUs);
      Require(Drained and (S.Accepted=S.Finished) and
        (S.Accepted=S.Responses),'Drain incomplete');
      // SynDaemonIntercept intercetta anche SIGABRT: non trasformarlo
      // in un arresto riuscito per il supervisore.
      Require((StopSignal=SIGTERM) or (StopSignal=SIGINT),'Unexpected stop signal');
    finally C.Free end;
  finally G.Free end;
end;
function Run:Integer;
var Port,WorkMs:Integer;
begin
  Result:=2;
  try
    if (ParamCount=1) and (ParamStr(1)='local') then LocalTest(nil)
    else
    begin
      if (ParamCount<>3) or (ParamStr(1)<>'serve') or
         not TryStrToInt(ParamStr(2),Port) or
         not TryStrToInt(ParamStr(3),WorkMs) or
         (Port<1024) or (Port>65535) or (WorkMs<0) or (WorkMs>2000) then Exit;
      Serve(Port,WorkMs);
    end;
    WriteLn('PASS Lab 28'); Result:=0;
  except on E:Exception do
    begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 28 - lifecycle')
  else ExitCode:=Run;
end.
