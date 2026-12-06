program Lab23cSingleWriter;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils,mormot.core.test,lab.native.runner,lab.temp.db,mormot.core.os,mormot.db.raw.sqlite3.static,
  lab.writer.contracts,lab.writer.queue,lab.writer.store;
type
  TWriterTests=class(TSynTestCase)
  published
    procedure FifoAndCancellation;
    procedure Rollback;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Writer;
  end;
procedure TWriterTests.FifoAndCancellation;
var Q:TBoundedQueue; R:TWriteRow; S:TQueueStats;
begin
  Q:=TBoundedQueue.Create(2);
  try
    if not Check(Q.Push(MakeRow(1)),'First push') then Exit;
    if not Check(Q.Push(MakeRow(2)),'Second push') then Exit;
    if Check(Q.Pop(R),'First pop') then Check(R.SeqNo=1,'FIFO first');
    if Check(Q.Pop(R),'Second pop') then Check(R.SeqNo=2,'FIFO second');
    S:=Q.Stats;
    Check((S.Peak=2) and (S.Accepted=2) and (S.Taken=2),'Accounting');
    Q.Cancel;
    Check(not Q.Push(MakeRow(3)),'Reject after cancel');
    Check(not Q.Pop(R),'Pop after cancel');
  finally Q.Free end;
end;
procedure TWriterTests.Rollback;
var Tmp:TLabTempDb; S:TWriterStore; Rows:TWriteRows; Raised:Boolean; I:Integer;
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
      Check(Raised,'Injected rollback');
      Check(S.CommitRows(Rows,Length(Rows),False)>=0,'Same unique rows committed after rollback');
    finally S.Free end;
    Check(Tmp.Cleanup,'Fixture removed');
  finally Tmp.Free end;
end;
procedure TLabSuite.Writer;
begin AddCase(TWriterTests) end;

function Run:Integer;
var
  Q:TBoundedQueue; Store:TWriterStore; P:array of TProducer; Rows:TWriteRows;
  S:TQueueStats; I,N,Workers,Capacity,Chunk,Count,Committed,Tx:Integer;
  Start,Stop,CommitUs,Delta,MaxCommit:Int64;
  Inject,Fault:Boolean;
begin
  Result:=2;
  if (ParamCount<5) or (ParamCount>6) then Exit;
  if not TryStrToInt(ParamStr(2),N) or not TryStrToInt(ParamStr(3),Workers) or
    not TryStrToInt(ParamStr(4),Capacity) or not TryStrToInt(ParamStr(5),Chunk) then Exit;
  Inject:=ParamCount=6;
  if Inject and (ParamStr(6)<>'rollback') then Exit;
  if (N<1) or (N>1000000) or (Workers<1) or (Workers>32) or
    (Capacity<1) or (Capacity>65536) or (Chunk<1) or (Chunk>10000) or
    (Inject and (N<=Chunk)) then Exit;
  Q:=nil; Store:=nil;
  try
    try
      Q:=TBoundedQueue.Create(Capacity);
      Store:=TWriterStore.Create(ParamStr(1));
      Store.Report;
      SetLength(P,Workers); SetLength(Rows,Chunk);
      Committed:=0; Tx:=0; CommitUs:=0; MaxCommit:=0; Fault:=False;
      QueryPerformanceMicroSeconds(Start);
      try
        for I:=0 to Workers-1 do
        begin
          P[I]:=TProducer.Create(Q,I+1,Workers,N);
          P[I].Start;
        end;
        try
          while Committed<N do
          begin
            Count:=N-Committed;
            if Count>Chunk then Count:=Chunk;
            for I:=0 to Count-1 do
              if not Q.Pop(Rows[I]) then raise Exception.Create('Queue cancelled unexpectedly');
            // Nessun lock della queue durante SQLite. ACK solo dopo commit.
            Delta:=Store.CommitRows(Rows,Count,Inject and (Tx=1));
            Inc(Committed,Count); Inc(Tx); Inc(CommitUs,Delta);
            if Delta>MaxCommit then MaxCommit:=Delta;
          end;
        except
          on E:EInjectedRollback do begin Fault:=True; Q.Cancel end;
        end;
      finally
        Q.Cancel; // risveglia producer bloccati anche in caso di errore
        for I:=0 to High(P) do
          if P[I]<>nil then P[I].WaitFor;
      end;
      QueryPerformanceMicroSeconds(Stop);
      for I:=0 to High(P) do
        if P[I].Failed then raise Exception.Create('Producer failed');
      S:=Q.Stats;
      if (S.Peak>Capacity) or (S.Taken>S.Accepted) or (Committed>S.Taken) or
         (Fault<>Inject) or (Stop<=Start) then raise Exception.Create('Invariant failed');
      if not Fault and ((Committed<>N) or (S.Accepted<>N) or (S.Taken<>N)) then
        raise Exception.Create('Incomplete drain');
      if Fault and ((Committed<>Chunk) or (Tx<>1)) then raise Exception.Create('Rollback invariant failed');
      WriteLn('RESULT ',N,' ',Workers,' ',Capacity,' ',Chunk,' ',S.Accepted,' ',S.Taken,' ',
        Committed,' ',Tx,' ',S.Peak,' ',S.ProducerWaits,' ',S.ConsumerWaits,' ',
        Stop-Start,' ',CommitUs,' ',MaxCommit,' ',Ord(Fault));
      if Fault then Result:=3 else Result:=0;
    finally
      for I:=0 to High(P) do P[I].Free;
      Store.Free; Q.Free;
    end;
  except
    on E:Exception do begin WriteLn(StdErr,'FAIL ',E.ClassName,': ',E.Message); Result:=1 end;
  end;
end;
begin
  if ParamCount=0 then RunNativeSuite(TLabSuite,'Lab 23c - storage')
  else ExitCode:=Run;
end.
