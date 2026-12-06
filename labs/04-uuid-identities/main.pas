program Lab04UuidIdentities;

{$mode delphi}{$H+}

uses
  SysUtils,
  mormot.core.base,
  mormot.orm.core,
  // Il motore SQLite statico deve essere registrato nel blocco initialization
  // della unit; senza questa dipendenza il server compila ma fallisce a runtime.
  mormot.db.raw.sqlite3.static,
  mormot.rest.sqlite3;

type
  // Primo confronto: TID per l'ORM, UUID testuale canonico come public identity.
  // NON è ancora una decisione definitiva su TGuid e sul mapping PostgreSQL.
  TOrmLabEntity = class(TOrm)
  private
    FPublicId: RawUtf8;
  published
    property PublicId: RawUtf8 read FPublicId write FPublicId;
  end;

function NewPublicId: RawUtf8;
var
  G: TGUID;
  S: string;
begin
  if CreateGUID(G) <> 0 then
    raise Exception.Create('Unable to obtain a GUID');
  S := GUIDToString(G);
  // GUIDToString usa spesso graffe e maiuscole; l'API pubblica no.
  Result := RawUtf8(LowerCase(Copy(S, 2, 36)));
end;

var
  Server: TRestServerDB;
  Entity, Loaded: TOrmLabEntity;
  InternalId: TID;
  PublicId: RawUtf8;
begin
  PublicId := NewPublicId;
  if (Length(PublicId) <> 36) or (PublicId[9] <> '-') then
    raise Exception.Create('Non-canonical UUID format');

  Server := TRestServerDB.CreateWithOwnModel([TOrmLabEntity], False);
  try
    Server.Server.CreateMissingTables;
    Entity := TOrmLabEntity.Create;
    try
      Entity.PublicId := PublicId;
      InternalId := Server.Orm.Add(Entity, True);
      if InternalId <= 0 then
        raise Exception.Create('ORM failed to persist public ID');
    finally
      Entity.Free;
    end;

    Loaded := TOrmLabEntity.Create;
    try
      if not Server.Orm.Retrieve(InternalId, Loaded) then
        raise Exception.Create('ORM Retrieve failed');
      if Loaded.PublicId <> PublicId then
        raise Exception.Create('UUID value changed after persistence');
      WriteLn('Internal TID: ', InternalId);
      WriteLn('Public UUID: ', PublicId);
      WriteLn('PASS Lab 04: independent ORM and public identities');
    finally
      Loaded.Free;
    end;
  finally
    Server.Free;
  end;
end.
