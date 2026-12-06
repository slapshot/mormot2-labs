program Lab04UuidIdentities;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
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

type
  TLabCase = class(TSynTestCase)
  published
    procedure IndependentIdentities;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TLabCase.IndependentIdentities;
var
  Server: TRestServerDB;
  Entity, Loaded: TOrmLabEntity;
  InternalId: TID;
  PublicId: RawUtf8;
begin
  PublicId := NewPublicId;
  Check(Length(PublicId) = 36, 'UUID length');
  if Length(PublicId) <> 36 then Exit;
  Check((PublicId[9] = '-') and (PublicId[14] = '-') and
    (PublicId[19] = '-') and (PublicId[24] = '-'), 'UUID separators');

  Server := TRestServerDB.CreateWithOwnModel([TOrmLabEntity], False);
  try
    Server.Server.CreateMissingTables;
    Entity := TOrmLabEntity.Create;
    try
      Entity.PublicId := PublicId;
      InternalId := Server.Orm.Add(Entity, True);
      Check(InternalId > 0, 'ORM physical ID');
      if InternalId <= 0 then Exit;
    finally
      Entity.Free;
    end;

    Loaded := TOrmLabEntity.Create;
    try
      Check(Server.Orm.Retrieve(InternalId, Loaded), 'ORM Retrieve');
      Check(Loaded.PublicId = PublicId, 'Public identity preserved');
      WriteLn('Internal TID: ', InternalId);
      WriteLn('Public UUID: ', PublicId);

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
  TLabSuite.RunAsConsole('Lab 04 - native regression');
end.
