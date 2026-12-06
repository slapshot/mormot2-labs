program Lab03OrmSqlite;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  mormot.core.base,
  mormot.orm.core,
  // Registra automaticamente il motore SQLite statico all'avvio.
  // Il solo TRestServerDB non inizializza la variabile globale sqlite3.
  mormot.db.raw.sqlite3.static,
  mormot.rest.sqlite3;

type
  // Oggetto persistente: l'ORM riconosce ID ed i campi published.
  TOrmLabAsset = class(TOrm)
  private
    FLabel: RawUtf8;
  published
    property LabelText: RawUtf8 read FLabel write FLabel;
  end;

type
  TLabCase = class(TSynTestCase)
  published
    procedure AddAndRetrieve;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TLabCase.AddAndRetrieve;
var
  Server: TRestServerDB;
  Asset, Loaded: TOrmLabAsset;
  InsertedID: TID;
begin
  // CreateWithOwnModel fa possedere al server sia il modello sia il DB SQLite.
  Server := TRestServerDB.CreateWithOwnModel([TOrmLabAsset], False);
  try
    Server.Server.CreateMissingTables;
    Asset := TOrmLabAsset.Create;
    try
      Asset.LabelText := 'sample-linux-host';
      InsertedID := Server.Orm.Add(Asset, True);
      Check(InsertedID > 0, 'ORM Add');
      if InsertedID <= 0 then Exit;
    finally
      Asset.Free;
    end;

    Loaded := TOrmLabAsset.Create;
    try
      Check(Server.Orm.Retrieve(InsertedID, Loaded), 'ORM Retrieve');
      Check(Loaded.LabelText = 'sample-linux-host', 'Persisted field');
      WriteLn('ORM ID: ', InsertedID);

    finally
      Loaded.Free;
    end;
  finally
    Server.Free;
  end;
end;

procedure TLabSuite.Behaviors;
begin
  AddCase(TLabCase);
end;

begin
  TLabSuite.RunAsConsole('Lab 03 - native regression');
end.
