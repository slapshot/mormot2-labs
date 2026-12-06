program HeartbeatNativeTesting;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.base,
  mormot.core.text,
  mormot.core.json,
  mormot.core.test,
  mormot.orm.core,
  // Il motore SQLite statico non viene inizializzato importando il solo ORM.
  mormot.db.raw.sqlite3.static,
  mormot.rest.sqlite3;

type
  // Questo DTO non e' una tabella: usiamo la RTTI di TSynPersistent.
  TTestProbeDto = class(TSynPersistent)
  private
    FMetric: RawUtf8;
    FInterval: Integer;
  published
    property Metric: RawUtf8 read FMetric write FMetric;
    property Interval: Integer read FInterval write FInterval;
  end;

  // Una entita' TOrm serve a provare persistenza e transazioni.
  TOrmTestSample = class(TOrm)
  private
    FLabel: RawUtf8;
  published
    property LabelText: RawUtf8 read FLabel write FLabel;
  end;

  // I metodi published sono scoperti dalla RTTI del test runner di mORMot2.
  TLabBehaviorTests = class(TSynTestCase)
  published
    procedure JsonRoundTripDoesNotModifyInput;
    procedure OrmAddAndRetrieve;
    procedure RollbackRemovesBothRecords;
  end;

  // Una suite puo' raggruppare diversi TSynTestCase tramite AddCase().
  TLabSuite = class(TSynTests)
  published
    procedure FrameworkBehaviors;
  end;

procedure TLabBehaviorTests.JsonRoundTripDoesNotModifyInput;
var
  A, B: TTestProbeDto;
  Json, Original: RawUtf8;
begin
  A := TTestProbeDto.Create;
  try
    A.Metric := 'linux.heartbeat';
    A.Interval := 30;
    Json := ObjectToJson(A);
    // Copia fisica del buffer per evitare false conferme dovute al
    // reference counting delle stringhe RawUtf8.
    Original := Copy(Json, 1, Length(Json));

    // Check() e CheckEqual() registrano asserzioni e fallimenti nel runner.
    Check(IsValidJson(Json, True), 'Expected strict JSON');

    B := TTestProbeDto.Create;
    try
      Check(ObjectLoadJson(B, Json), 'JSON deserialization must succeed');
      CheckEqual(B.Metric, A.Metric, 'Metric changed during JSON round-trip');
      CheckEqual(B.Interval, A.Interval, 'Interval changed during JSON round-trip');
      // JsonToObject() puo' modificare il buffer: ObjectLoadJson() non deve farlo.
      CheckEqual(Json, Original, 'JSON input mutated by the parser');
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
end;

procedure TLabBehaviorTests.OrmAddAndRetrieve;
var
  Server: TRestServerDB;
  A, B: TOrmTestSample;
  ID: TID;
begin
  // Il server possiede il TOrmModel; SQLite usa uno storage solo in memoria.
  Server := TRestServerDB.CreateWithOwnModel([TOrmTestSample], False);
  try
    Server.Server.CreateMissingTables;
    A := TOrmTestSample.Create;
    try
      A.LabelText := 'original';
      ID := Server.Orm.Add(A, True);
      Check(ID > 0, 'Insert must return a positive physical TID');
    finally
      A.Free;
    end;
    B := TOrmTestSample.Create;
    try
      Check(Server.Orm.Retrieve(ID, B), 'Retrieve must succeed');
      CheckEqual(B.LabelText, RawUtf8('original'), 'Persisted value differs');
    finally
      B.Free;
    end;
  finally
    Server.Free;
  end;
end;

procedure TLabBehaviorTests.RollbackRemovesBothRecords;
var
  Server: TRestServerDB;
  A, B: TOrmTestSample;
  IdA, IdB: TID;
begin
  Server := TRestServerDB.CreateWithOwnModel([TOrmTestSample], False);
  try
    Server.Server.CreateMissingTables;
    A := TOrmTestSample.Create;
    B := TOrmTestSample.Create;
    try
      A.LabelText := 'first';
      B.LabelText := 'second';

      Check(Server.Orm.TransactionBegin(TOrmTestSample), 'Begin failed');
      try
        IdA := Server.Orm.Add(A, True);
        IdB := Server.Orm.Add(B, True);
        Check((IdA > 0) and (IdB > 0), 'Insert within transaction failed');
      finally
        // Il test forza un RollBack anche quando Add() riesce.
        Server.Orm.RollBack;
      end;

      // CreateWithOwnModel ha un DB in-memory nuovo per ogni test.
      Check(not Server.Orm.Retrieve(IdA, A), 'First row survived rollback');
      Check(not Server.Orm.Retrieve(IdB, B), 'Second row survived rollback');
    finally
      B.Free;
      A.Free;
    end;
  finally
    Server.Free;
  end;
end;

procedure TLabSuite.FrameworkBehaviors;
begin
  AddCase(TLabBehaviorTests);
end;

begin
  // RunAsConsole scopre i metodi published ed imposta ExitCode=1 sui fallimenti.
  // Non richiede alcun server esterno, database persistente o credenziali.
  TLabSuite.RunAsConsole('Heartbeat - native mORMot2 tests');
end.
