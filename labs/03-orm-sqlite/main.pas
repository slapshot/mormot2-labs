program Lab03OrmSqlite;

{$mode delphi}{$H+}

uses
  SysUtils,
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
      if InsertedID <= 0 then
        raise Exception.Create('ORM Add failed');
    finally
      Asset.Free;
    end;

    Loaded := TOrmLabAsset.Create;
    try
      if not Server.Orm.Retrieve(InsertedID, Loaded) then
        raise Exception.Create('ORM Retrieve failed');
      if Loaded.LabelText <> 'sample-linux-host' then
        raise Exception.Create('Persisted field differs');
      WriteLn('ORM ID: ', InsertedID);
      WriteLn('PASS Lab 03: SQLite in-memory ORM Add/Retrieve');
    finally
      Loaded.Free;
    end;
  finally
    Server.Free;
  end;
end.
