program Lab12SqlitePersistence;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  // Necessario per registrare la libreria SQLite statica del pin mORMot2.
  mormot.db.raw.sqlite3.static,
  lab.persist.contracts,
  lab.persist.application,
  lab.persist.sqlite;

type
  TLabFakeWriter = class(TInterfacedObject, ILabAtomicEvidenceWriter)
  public
    Calls: Integer;
    RaiseOnAppend: Boolean;
    function Append(const Value: TLabPersistEvidence;
      out Receipt: TLabWriteReceipt): Boolean;
  end;

  TLab12Tests = class(TSynTestCase)
  published
    procedure InvalidEvidenceNeverTouchesTheStore;
    procedure ApplicationCallsTheInjectedPort;
    procedure PortFailurePropagatesWithoutFakeSuccess;
    procedure MissingWriterIsRejected;
  end;

  TLab12Suite = class(TSynTests)
  published
    procedure PersistenceBoundaries;
  end;

function Sample: TLabPersistEvidence;
begin
  Result := Default(TLabPersistEvidence);
  Result.ProducerKey := 'producer-1';
  Result.EventKey := 'event-1';
  Result.AssetKey := 'asset-1';
  Result.MonitorKey := 'monitor-1';
  Result.CollectedAtMs := 99000;
  Result.ReceivedAtMs := 100000;
  Result.HealthCode := 1;
end;

function TLabFakeWriter.Append(const Value: TLabPersistEvidence;
  out Receipt: TLabWriteReceipt): Boolean;
begin
  Inc(Calls);
  if RaiseOnAppend then
    raise Exception.Create('Injected storage fault');
  Receipt.ObservationId := 41;
  Receipt.WorkId := 42;
  Result := True;
end;

procedure TLab12Tests.InvalidEvidenceNeverTouchesTheStore;
var
  Writer: TLabFakeWriter;  // borrowed: owned by KeepAlive
  KeepAlive: ILabAtomicEvidenceWriter;
  Service: TLabPersistIngest;
  Input: TLabPersistEvidence;
  Receipt: TLabWriteReceipt;
begin
  Writer := TLabFakeWriter.Create;
  KeepAlive := Writer;
  Service := TLabPersistIngest.Create(KeepAlive);
  try
    Input := Sample;
    Input.ProducerKey := '';
    Check(not Service.RecordAccepted(Input, Receipt));
    Check(Writer.Calls = 0, 'Invalid value never reaches DB adapter');
    Check(Receipt.ObservationId = 0);
    Input := Sample;
    Input.ReceivedAtMs := 98000;
    Check(not Service.RecordAccepted(Input, Receipt));
    Check(Writer.Calls = 0, 'Time inconsistency rejected up front');
  finally
    Service.Free;
    KeepAlive := nil;
    Writer := nil;
  end;
end;

procedure TLab12Tests.ApplicationCallsTheInjectedPort;
var
  Writer: TLabFakeWriter;
  KeepAlive: ILabAtomicEvidenceWriter;
  Service: TLabPersistIngest;
  Receipt: TLabWriteReceipt;
begin
  Writer := TLabFakeWriter.Create;
  KeepAlive := Writer;
  Service := TLabPersistIngest.Create(KeepAlive);
  try
    Check(Service.RecordAccepted(Sample, Receipt));
    Check(Writer.Calls = 1, 'Use case delegates to interface');
    Check((Receipt.ObservationId = 41) and (Receipt.WorkId = 42));
  finally
    Service.Free;
    KeepAlive := nil;
    Writer := nil;
  end;
end;

procedure TLab12Tests.PortFailurePropagatesWithoutFakeSuccess;
var
  Writer: TLabFakeWriter;
  KeepAlive: ILabAtomicEvidenceWriter;
  Service: TLabPersistIngest;
  Receipt: TLabWriteReceipt;
  Raised: Boolean;
begin
  Writer := TLabFakeWriter.Create;
  KeepAlive := Writer;
  Writer.RaiseOnAppend := True;
  Service := TLabPersistIngest.Create(KeepAlive);
  try
    Raised := False;
    try
      Service.RecordAccepted(Sample, Receipt);
    except
      on E: Exception do Raised := True;
    end;
    Check(Raised, 'Persistence failure must not be swallowed');
    Check(Writer.Calls = 1);
  finally
    Service.Free;
    KeepAlive := nil;
    Writer := nil;
  end;
end;

procedure TLab12Tests.MissingWriterIsRejected;
var
  Writer: ILabAtomicEvidenceWriter;
  Raised: Boolean;
  Service: TLabPersistIngest;
begin
  Writer := nil;
  Raised := False;
  try
    Service := TLabPersistIngest.Create(Writer);
    Service.Free;
  except
    on E: Exception do Raised := True;
  end;
  Check(Raised, 'Missing dependency is a configuration error');
end;

procedure TLab12Suite.PersistenceBoundaries;
begin
  AddCase(TLab12Tests);
end;

procedure RunFileCommand(const Command, DbFile: string;
  ObservationId, WorkId: Int64);
var
  Concrete: TLabSqliteEvidenceStore; // borrowed alias until Ref=nil
  Ref: ILabAtomicEvidenceWriter;
  Service: TLabPersistIngest;
  Receipt: TLabWriteReceipt;
  Value: TLabPersistEvidence;
  LinkedObservation, DueAt: Int64;
  MonitorKey: string;
  SawFailure: Boolean;
begin
  Concrete := TLabSqliteEvidenceStore.Create(DbFile);
  Ref := Concrete;
  Service := TLabPersistIngest.Create(Ref);
  try
    if Command = 'config' then
    begin
      if not Concrete.SqliteSettingsValid then
        raise Exception.Create('WAL/FULL/NORMAL mismatch');
      WriteLn('CONFIG_OK,WAL=1,SYNCHRONOUS=FULL,LOCKING=NORMAL');
    end
    else if Command = 'write' then
    begin
      if not Service.RecordAccepted(Sample, Receipt) then
        raise Exception.Create('SQLite ORM append rejected');
      WriteLn('WRITTEN,observation_id=', Receipt.ObservationId,
        ',work_id=', Receipt.WorkId);
    end
    else if Command = 'verify' then
    begin
      if not Concrete.ReadObservation(ObservationId, Value) then
        raise Exception.Create('Committed observation missing after reopen');
      if (Value.ProducerKey <> 'producer-1') or
         (Value.EventKey <> 'event-1') or
         (Value.AssetKey <> 'asset-1') or
         (Value.CollectedAtMs <> 99000) or
         (Value.ReceivedAtMs <> 100000) or
         (Value.HealthCode <> 1) then
        raise Exception.Create('Observation data mismatch after reopen');
      if not Concrete.ReadWork(WorkId, LinkedObservation, DueAt,
        MonitorKey) then
        raise Exception.Create('Committed evaluation work missing');
      if (LinkedObservation <> ObservationId) or (DueAt <> 160000) or
         (MonitorKey <> 'monitor-1') then
        raise Exception.Create('Evaluation work mismatch after reopen');
      WriteLn('REOPEN_OK,observation_id=', ObservationId,
        ',work_id=', WorkId);
    end
    else if Command = 'rollback' then
    begin
      Concrete.FailAfterFirstInsertOnce;
      SawFailure := False;
      try
        Service.RecordAccepted(Sample, Receipt);
      except
        on E: Exception do
          if Pos('Injected failure after observation insert', E.Message) > 0 then
            SawFailure := True
          else
            raise;
      end;
      if not SawFailure then
        raise Exception.Create('Fault injection did not trigger rollback');
      WriteLn('ROLLBACK_INJECTED_OK');
    end
    else if Command = 'duplicate' then
    begin
      SawFailure := False;
      try
        Service.RecordAccepted(Sample, Receipt);
      except
        on E: Exception do
        begin
          // NON mascherare qualsiasi errore (per esempio SQLITE_BUSY)
          // come se fosse un duplicate: questo ramo e' solo un test CLI.
          // L'ACK idempotente con codici DB verificati sara' separato.
          if (Pos('Observation insert rejected', E.Message) = 0) and
             (Pos('unique', LowerCase(E.Message)) = 0) and
             (Pos('constraint', LowerCase(E.Message)) = 0) then
            raise;
          SawFailure := True;
        end;
      end;
      if not SawFailure then
        raise Exception.Create('Duplicate unexpectedly accepted by ORM');
      WriteLn('DUPLICATE_REJECTED');
    end;
  finally
    Service.Free;
    Ref := nil;
    Concrete := nil;
  end;
end;

var
  ObservationId, WorkId: Int64;
  Valid: Boolean;
  Command: string;
begin
  ObservationId := 0;
  WorkId := 0;
  // CLI autonoma per i test black-box multi-processo. TSynTests si avvia
  // con zero argomenti: ParamStr(1) altrimenti e' interpretato come file.
  if ParamCount = 0 then
    TLab12Suite.RunAsConsole('Heartbeat - Lab 12 persistence boundaries')
  else
  begin
    Valid := (ParamCount >= 2) and (ParamCount <= 4);
    if Valid then
    begin
      Command := ParamStr(1);
      Valid := (ParamStr(2) <> '') and
        (((ParamCount = 2) and
          ((Command = 'write') or (Command = 'rollback') or
           (Command = 'duplicate') or (Command = 'config'))) or
         ((ParamCount = 4) and (Command = 'verify')));
      if Valid and (Command = 'verify') then
        Valid := TryStrToInt64(ParamStr(3), ObservationId) and
          TryStrToInt64(ParamStr(4), WorkId) and
          (ObservationId > 0) and (WorkId > 0);
    end;
    if not Valid then
    begin
      WriteLn('Usage: 12-sqlite-persistence [write|rollback|duplicate|config <dbfile>] | verify <dbfile> <observation_id> <work_id>');
      ExitCode := 2;
    end
    else
      RunFileCommand(ParamStr(1), ParamStr(2), ObservationId, WorkId);
  end;
end.
