program Lab23c2TimedBatch;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,
  lab.flush.contracts,lab.flush.queue,lab.flush.store;
type
  TReceipt=record
    SeqNo,LatencyUs:Int64;
    Batch:Integer;
  end;
  TBatchInfo=record
    Count:Integer;
    Reason:TFlushReason;
    CommitUs:Int64;
  end;
const ReasonNames:array[TFlushReason] of string=('full','deadline','drain');
// Gate deterministico: nessuna Sleep, nessun database e nessuna soglia prestazionale.
// Una deadline gia' scaduta non deve impedire di consumare il backlog.
function ProbeExpired(const Mode:string; Test:TSynTestCase=nil):Integer;
var Q:TBoundedQueue; R:TWriteRow; Deadline:Int64;
  procedure Verify(B:Boolean; const Msg:string);
  begin
    if Test<>nil then Test.Check(B,Msg);
    if not B then raise Exception.Create(Msg);
  end;
begin
  Result:=2;
  if (Mode<>'ring') and (Mode<>'native') then Exit;
  Q:=TBoundedQueue.Create(2,Mode='native');
  try
    Verify(Q.Push(MakeRow(1)),'First push');
    Verify(Q.Push(MakeRow(2)),'Second push');
    QueryPerformanceMicroSeconds(Deadline);
    Dec(Deadline);
    Verify(Q.PopUntil(R,Deadline)=prRow,'Expired backlog first row');
    Verify(R.SeqNo=1,'FIFO first row');
    Verify(Q.PopUntil(R,Deadline)=prRow,'Expired backlog second row');
    Verify(R.SeqNo=2,'FIFO second row');
    Verify(Q.PopUntil(R,Deadline)=prTimeout,'Expired empty queue');
    Q.Cancel;
    Verify(Q.PopUntil(R,Deadline)=prCancelled,'Cancelled queue');
    WriteLn('PASS expired backlog ',Mode);
    Result:=0;
  finally Q.Free end;
end;
type
  TTimedTests=class(TSynTestCase)
  published
    procedure ExpiredRing;
    procedure ExpiredNative;
    procedure Rollback;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure TimedBatch;
  end;
procedure TTimedTests.ExpiredRing;
begin Check(ProbeExpired('ring',Self)=0,'Ring backlog') end;
procedure TTimedTests.ExpiredNative;
begin Check(ProbeExpired('native',Self)=0,'Native backlog') end;
procedure TTimedTests.Rollback;
var Tmp:TLabTempDb; S:TWriterStore; Rows:TWriteRows; I:Integer; Raised:Boolean;
begin
  SetLength(Rows,3);
  for I:=0 to High(Rows) do Rows[I]:=MakeRow(I+1);
  Tmp:=TLabTempDb.Create;
  try
    S:=TWriterStore.Create(Tmp.Path);
    try
      Raised:=False;
      try S.CommitRows(Rows,Length(Rows),True)
      except on E:EInjectedRollback do Raised:=True end;
      Check(Raised,'Expected rollback');
      Check(S.CommitRows(Rows,Length(Rows),False)>=0,'Retry after rollback');
    finally S.Free end;
    Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.TimedBatch;
begin AddCase(TTimedTests) end;

function Run:Integer;
var
  Q:TBoundedQueue; Store:TWriterStore; P:array of TProducer; Rows:TWriteRows;
  Receipts:array of TReceipt; Batches:array of TBatchInfo;
  S:TQueueStats; I,J,N,Workers,Capacity,Chunk,FlushMs,PaceMs,Count,Committed,Tx:Integer;
  Start,Stop,Deadline,NowUs,Delta:Int64;
  Native,Inject,Fault:Boolean; R:TPopResult; Reason:TFlushReason;
begin
  Result:=2;
  if (ParamCount=2) and (ParamStr(1)='probe-expired') then
  begin
    try Result:=ProbeExpired(ParamStr(2))
    except on E:Exception do begin WriteLn(StdErr,'FAIL ',E.Message); Result:=1 end end;
    Exit;
  end;
  if (ParamCount<8) or (ParamCount>9) then Exit;
  if not TryStrToInt(ParamStr(2),N) or not TryStrToInt(ParamStr(3),Workers) or
    not TryStrToInt(ParamStr(4),Capacity) or not TryStrToInt(ParamStr(5),Chunk) or
    not TryStrToInt(ParamStr(6),FlushMs) or not TryStrToInt(ParamStr(7),PaceMs) then Exit;
  if (ParamStr(8)<>'ring') and (ParamStr(8)<>'native') then Exit;
  Native:=ParamStr(8)='native';
  Inject:=ParamCount=9;
  if Inject and (ParamStr(9)<>'rollback') then Exit;
  if (N<1) or (N>100000) or (Workers<1) or (Workers>32) or
    (Capacity<1) or (Capacity>65536) or (Chunk<1) or (Chunk>10000) or
    (FlushMs<0) or (FlushMs>1000) or (PaceMs<0) or (PaceMs>100) or
    (Inject and (N<=Chunk)) then Exit;
  Q:=nil; Store:=nil;
  try
    try
      Q:=TBoundedQueue.Create(Capacity,Native);
      Store:=TWriterStore.Create(ParamStr(1));
      Store.Report;
      SetLength(P,Workers); SetLength(Rows,Chunk);
      // Telemetria preallocata O(N), separata dalla memoria bounded del writer.
      // Nessun output per record durante la finestra temporizzata.
      SetLength(Receipts,N); SetLength(Batches,N);
      Committed:=0; Tx:=0; Fault:=False;
      QueryPerformanceMicroSeconds(Start);
      try
        for I:=0 to Workers-1 do
        begin
          P[I]:=TProducer.Create(Q,I+1,Workers,N,PaceMs);
          P[I].Start;
        end;
        try
          while Committed<N do
          begin
            if Q.PopUntil(Rows[0],0)<>prRow then raise Exception.Create('Idle watchdog or cancellation');
            Count:=1; Deadline:=0;
            if FlushMs>0 then Deadline:=Rows[0].AdmittedUs+Int64(FlushMs)*1000;
            Reason:=frDrain;
            while (Count<Chunk) and (Committed+Count<N) do
            begin
              R:=Q.PopUntil(Rows[Count],Deadline);
              if R=prCancelled then raise Exception.Create('Queue cancelled');
              if R=prTimeout then
              begin
                if Deadline=0 then raise Exception.Create('Idle watchdog');
                Reason:=frDeadline; Break;
              end;
              Inc(Count);
            end;
            if Count=Chunk then Reason:=frFull;
            Delta:=Store.CommitRows(Rows,Count,Inject and (Tx=1));
            // Receipt = osservazione locale dopo il commit, non ACK di rete.
            QueryPerformanceMicroSeconds(NowUs);
            Batches[Tx].Count:=Count;
            Batches[Tx].Reason:=Reason;
            Batches[Tx].CommitUs:=Delta;
            Inc(Tx);
            for J:=0 to Count-1 do
            begin
              Receipts[Committed+J].SeqNo:=Rows[J].SeqNo;
              Receipts[Committed+J].LatencyUs:=NowUs-Rows[J].AdmittedUs;
              Receipts[Committed+J].Batch:=Tx;
            end;
            Inc(Committed,Count);
          end;
        except
          on E:EInjectedRollback do begin Fault:=True; Q.Cancel end;
        end;
      finally
        Q.Cancel;
        for I:=0 to High(P) do if P[I]<>nil then P[I].WaitFor;
      end;
      QueryPerformanceMicroSeconds(Stop);
      for I:=0 to High(P) do if P[I].Failed then raise Exception.Create('Producer failed');
      S:=Q.Stats;
      if (S.Peak>Capacity) or (S.Taken>S.Accepted) or (Committed>S.Taken) or
        (Fault<>Inject) or (Stop<=Start) then raise Exception.Create('Invariant failed');
      if not Fault and ((Committed<>N) or (S.Accepted<>N) or (S.Taken<>N)) then raise Exception.Create('Incomplete drain');
      if Fault and (Tx<>1) then raise Exception.Create('Rollback invariant failed');
      WriteLn('RESULT ',N,' ',Workers,' ',Capacity,' ',Chunk,' ',FlushMs,' ',PaceMs,' ',ParamStr(8),' ',
        S.Accepted,' ',S.Taken,' ',Committed,' ',Tx,' ',S.Peak,' ',S.ProducerWaits,' ',S.ConsumerWaits,' ',Stop-Start,' ',Ord(Fault));
      for I:=0 to Tx-1 do
        WriteLn('BATCH ',I+1,' ',Batches[I].Count,' ',ReasonNames[Batches[I].Reason],' ',Batches[I].CommitUs);
      for I:=0 to Committed-1 do
        WriteLn('RECEIPT ',Receipts[I].SeqNo,' ',Receipts[I].Batch,' ',Receipts[I].LatencyUs);
      if Fault then Result:=3 else Result:=0;
    finally
      for I:=0 to High(P) do P[I].Free;
      Store.Free; Q.Free;
    end;
  except on E:Exception do begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23c2 - native regression')
  else ExitCode:=Run;
end.
