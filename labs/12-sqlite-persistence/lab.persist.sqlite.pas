unit lab.persist.sqlite;

{$mode delphi}{$H+}

interface

uses
  SysUtils,
  mormot.core.base,
  // Nel pin 6dbdf7453 StringToUtf8/Utf8ToString sono dichiarate qui.
  // Le conversioni devono essere esplicite per evitare perdita di dati.
  mormot.core.unicode,
  mormot.orm.core,
  mormot.db.raw.sqlite3,
  mormot.rest.sqlite3,
  lab.persist.contracts;

type
  // Classi ORM locali al lab. L'application non deve mai importarle.
  // RawUtf8 con TOrm standard usa per default COLLATE SYSTEMNOCASE,
  // una collation privata di mORMot2, non disponibile nel lettore
  // SQLite Python. Per chiavi di identita' adottiamo invece il confronto
  // byte-esatto BINARY tramite l'antenato nativo del pin mORMot2.
  TOrmLab12Observation = class(TOrmCaseSensitive)
  private
    FProducerKey: RawUtf8;
    FEventKey: RawUtf8;
    FAssetKey: RawUtf8;
    FCollectedAtMs: Int64;
    FReceivedAtMs: Int64;
    FHealthCode: Integer;
  published
    property ProducerKey: RawUtf8 read FProducerKey write FProducerKey;
    property EventKey: RawUtf8 read FEventKey write FEventKey;
    property AssetKey: RawUtf8 read FAssetKey write FAssetKey;
    property CollectedAtMs: Int64 read FCollectedAtMs write FCollectedAtMs;
    property ReceivedAtMs: Int64 read FReceivedAtMs write FReceivedAtMs;
    property HealthCode: Integer read FHealthCode write FHealthCode;
  end;

  TOrmLab12EvalWork = class(TOrmCaseSensitive)
  private
    FObservationId: Int64;
    FMonitorKey: RawUtf8;
    FDueAtMs: Int64;
  published
    property ObservationId: Int64 read FObservationId write FObservationId;
    property MonitorKey: RawUtf8 read FMonitorKey write FMonitorKey;
    property DueAtMs: Int64 read FDueAtMs write FDueAtMs;
  end;

  // E' l'unico punto in cui il laboratorio conosce SQLite e TOrm.
  // Store e' TInterfacedObject: posseduto esclusivamente tramite interface.
  TLabSqliteEvidenceStore = class(TInterfacedObject, ILabAtomicEvidenceWriter)
  private
    FServer: TRestServerDB;
    FFailAfterObservation: Boolean;
  public
    constructor Create(const DatabaseFile: string);
    destructor Destroy; override;
    function Append(const Value: TLabPersistEvidence;
      out Receipt: TLabWriteReceipt): Boolean;

    // Fault injection e letture sono API diagnostiche del LAB, non del port.
    procedure FailAfterFirstInsertOnce;
    function ReadObservation(Id: Int64; out Value: TLabPersistEvidence): Boolean;
    function ReadWork(Id: Int64; out ObservationId, DueAtMs: Int64;
      out MonitorKey: string): Boolean;
    function SqliteSettingsValid: Boolean;
  end;

implementation

constructor TLabSqliteEvidenceStore.Create(const DatabaseFile: string);
begin
  inherited Create;
  if (DatabaseFile = '') or (DatabaseFile = ':memory:') then
    raise Exception.Create('Lab12 requires a real SQLite file');
  // NON usare CreateSqlite3(): nel pin imposta smOff/lmExclusive,
  // inadatti come default di durabilita' da validare qui.
  FServer := TRestServerDB.CreateWithOwnModel(
    [TOrmLab12Observation, TOrmLab12EvalWork], DatabaseFile, False);
  try
    // Esclusivamente dentro l'adapter; FULL privilegia durabilita'
    // rispetto al throughput e WAL facilita letture concomitanti.
    FServer.DB.LockingMode := lmNormal;
    FServer.DB.WALMode := True;
    FServer.DB.Synchronous := smFull;
    if not SqliteSettingsValid then
      raise Exception.Create('SQLite WAL/FULL/NORMAL settings not applied');

    FServer.Server.CreateMissingTables;

    // Vincolo atomico di dedup: non basta un SELECT applicativo.
    // E' una migrazione SQLite di prova, che dovra' essere riscritta
    // per PostgreSQL, NON SQL usato nel dominio.
    if not FServer.DB.ExecuteNoException(
       'CREATE UNIQUE INDEX IF NOT EXISTS ' +
       'UX_Lab12Observation_ProducerEvent ON ' +
       'Lab12Observation(ProducerKey,EventKey)') then
      raise Exception.Create('SQLite composite unique index failed');
  except
    FreeAndNil(FServer);
    raise;
  end;
end;

destructor TLabSqliteEvidenceStore.Destroy;
begin
  FreeAndNil(FServer);
  inherited Destroy;
end;

function TLabSqliteEvidenceStore.SqliteSettingsValid: Boolean;
begin
  Result := (FServer <> nil) and
    FServer.DB.WALMode and
    (FServer.DB.Synchronous = smFull) and
    (FServer.DB.LockingMode = lmNormal);
end;

procedure TLabSqliteEvidenceStore.FailAfterFirstInsertOnce;
begin
  FFailAfterObservation := True;
end;

function TLabSqliteEvidenceStore.Append(const Value: TLabPersistEvidence;
  out Receipt: TLabWriteReceipt): Boolean;
var
  Observation: TOrmLab12Observation;
  Work: TOrmLab12EvalWork;
  ObservationId, WorkId: TID;
  Begun: Boolean;
begin
  Result := False;
  Receipt.ObservationId := 0;
  Receipt.WorkId := 0;
  // La validazione e' ripetuta nell'adapter, cosi' neppure una chiamata
  // diretta alla classe concreta puo' scrivere una evidenza malformata.
  if (Value.ProducerKey = '') or (Value.EventKey = '') or
     (Value.AssetKey = '') or (Value.MonitorKey = '') or
     (Value.CollectedAtMs < 0) or
     (Value.ReceivedAtMs < Value.CollectedAtMs) or
     (Value.ReceivedAtMs > High(Int64) - 60000) then
    Exit;

  Observation := TOrmLab12Observation.Create;
  Work := TOrmLab12EvalWork.Create;
  try
    Observation.ProducerKey := StringToUtf8(Value.ProducerKey);
    Observation.EventKey := StringToUtf8(Value.EventKey);
    Observation.AssetKey := StringToUtf8(Value.AssetKey);
    Observation.CollectedAtMs := Value.CollectedAtMs;
    Observation.ReceivedAtMs := Value.ReceivedAtMs;
    Observation.HealthCode := Value.HealthCode;

    Work.MonitorKey := StringToUtf8(Value.MonitorKey);
    Work.DueAtMs := Value.ReceivedAtMs + 60000;

    // Il pin garantisce TransactionBegin/Commit/RollBack; questo spike
    // verifica l'atomicita' multi-tabella tramite processi separati.
    Begun := FServer.Orm.TransactionBegin(TOrmLab12Observation);
    if not Begun then
      raise Exception.Create('SQLite ORM transaction cannot begin');
    try
      ObservationId := FServer.Orm.Add(Observation, True);
      if ObservationId <= 0 then
        raise Exception.Create('Observation insert rejected (maybe duplicate)');
      if FFailAfterObservation then
      begin
        FFailAfterObservation := False;
        raise Exception.Create('Injected failure after observation insert');
      end;
      Work.ObservationId := ObservationId;
      WorkId := FServer.Orm.Add(Work, True);
      if WorkId <= 0 then
        raise Exception.Create('EvaluationWork insert failed');

      // RaiseException=True e' importante: non mascherare una commit fallita.
      FServer.Orm.Commit(1, True);
      Begun := False;
      Receipt.ObservationId := ObservationId;
      Receipt.WorkId := WorkId;
      Result := True;
    finally
      if Begun then
        FServer.Orm.RollBack;
    end;
  finally
    Work.Free;
    Observation.Free;
  end;
end;

function TLabSqliteEvidenceStore.ReadObservation(Id: Int64;
  out Value: TLabPersistEvidence): Boolean;
var
  Observation: TOrmLab12Observation;
begin
  Value := Default(TLabPersistEvidence);
  Observation := TOrmLab12Observation.Create;
  try
    Result := FServer.Orm.Retrieve(Id, Observation);
    if Result then
    begin
      Value.ProducerKey := Utf8ToString(Observation.ProducerKey);
      Value.EventKey := Utf8ToString(Observation.EventKey);
      Value.AssetKey := Utf8ToString(Observation.AssetKey);
      Value.CollectedAtMs := Observation.CollectedAtMs;
      Value.ReceivedAtMs := Observation.ReceivedAtMs;
      Value.HealthCode := Observation.HealthCode;
    end;
  finally
    Observation.Free;
  end;
end;

function TLabSqliteEvidenceStore.ReadWork(Id: Int64;
  out ObservationId, DueAtMs: Int64; out MonitorKey: string): Boolean;
var
  Work: TOrmLab12EvalWork;
begin
  ObservationId := 0;
  DueAtMs := 0;
  MonitorKey := '';
  Work := TOrmLab12EvalWork.Create;
  try
    Result := FServer.Orm.Retrieve(Id, Work);
    if Result then
    begin
      ObservationId := Work.ObservationId;
      DueAtMs := Work.DueAtMs;
      MonitorKey := Utf8ToString(Work.MonitorKey);
    end;
  finally
    Work.Free;
  end;
end;

end.
