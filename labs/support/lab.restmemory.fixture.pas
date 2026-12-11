unit lab.restmemory.fixture;
{$mode delphi}{$H+}
interface
uses
  SysUtils, mormot.core.base, mormot.db.core, mormot.orm.base, mormot.orm.core,
  mormot.orm.storage, mormot.rest.memserver;
type
  // Synthetic persistence entity, not an application domain object.
  TOrmLabMemoryItem = class(TOrm)
  private
    FLabelText: RawUtf8;
    FAmount: Int64;
  public
    TrackedFields: TFieldBits; // deliberately NOT published
  published
    property LabelText: RawUtf8 read FLabelText write FLabelText;
    property Amount: Int64 read FAmount write FAmount;
  end;
  TMemoryFixture = class
  private
    FServer: TRestServerFullMemory;
    FStorage: TRestStorageInMemory; // borrowed from server; never Free
  public
    constructor Create;
    destructor Destroy; override;
    function Add(const ALabel: RawUtf8; AAmount: Int64): TID;
    property Server: TRestServerFullMemory read FServer;
    property Storage: TRestStorageInMemory read FStorage;
  end;
procedure RequireMemory(Condition: Boolean; const Msg: string);
implementation
procedure RequireMemory(Condition: Boolean; const Msg: string);
begin
  if not Condition then raise Exception.Create(Msg);
end;
constructor TMemoryFixture.Create;
begin
  inherited Create;
  FServer := TRestServerFullMemory.CreateWithOwnModel([TOrmLabMemoryItem], False);
  FServer.Server.CreateMissingTables;
  FStorage := (FServer.OrmInstance as TRestOrmServerFullMemory).GetStorage(TOrmLabMemoryItem);
  RequireMemory(FStorage <> nil, 'Missing memory storage');
end;
destructor TMemoryFixture.Destroy;
begin
  FStorage := nil;
  FServer.Free;
  inherited Destroy;
end;
function TMemoryFixture.Add(const ALabel: RawUtf8; AAmount: Int64): TID;
var R: TOrmLabMemoryItem;
begin
  R := TOrmLabMemoryItem.Create;
  try
    R.LabelText := ALabel;
    R.Amount := AAmount;
    Result := FServer.Orm.Add(R, True);
    RequireMemory(Result > 0, 'ORM Add failed');
  finally R.Free end;
end;
end.
