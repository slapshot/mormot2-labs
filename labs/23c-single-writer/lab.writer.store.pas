unit lab.writer.store;
{$mode delphi}{$H+}
interface
uses SysUtils,lab.writer.contracts,mormot.rest.sqlite3;
type
  // Solo il coordinatore accede a questa istanza e alla connessione.
  EInjectedRollback=class(Exception);
  TWriterStore=class
  private
    FServer:TRestServerDB;
  public
    constructor Create(const Path:string);
    destructor Destroy; override;
    function CommitRows(const Rows:TWriteRows; Count:Integer; Inject:Boolean):Int64;
    procedure Report;
  end;
implementation
uses mormot.core.base,mormot.core.os,mormot.db.core,
     mormot.db.raw.sqlite3,mormot.orm.core;
type
  TOrmWriterRow=class(TOrmCaseSensitive)
  private
    FSeqNo,FAmount:Int64;
    FSensor:Integer;
  published
    property SeqNo:Int64 read FSeqNo write FSeqNo;
    property Sensor:Integer read FSensor write FSensor;
    property Amount:Int64 read FAmount write FAmount;
  end;
procedure Check(B:Boolean;const Msg:string);
begin
  if not B then raise Exception.Create(Msg);
end;
constructor TWriterStore.Create(const Path:string);
begin
  inherited Create;
  Check((Path<>'') and (Path<>':memory:') and not FileExists(Path) and
    not DirectoryExists(Path) and not FileExists(Path+'-wal') and
    not FileExists(Path+'-shm') and not FileExists(Path+'-journal'),'Expected new DB');
  FServer:=TRestServerDB.CreateWithOwnModel([TOrmWriterRow],Path,False);
  FServer.DB.LockingMode:=lmNormal;
  FServer.DB.WALMode:=True;
  FServer.DB.Synchronous:=smFull;
  FServer.DB.UseCache:=False;
  Check(FServer.DB.WALMode and (FServer.DB.Synchronous=smFull) and
    (FServer.DB.LockingMode=lmNormal) and not FServer.DB.UseCache,'Settings mismatch');
  FServer.Server.CreateMissingTables;
  FServer.DB.Execute('CREATE UNIQUE INDEX UX_Writer_SeqNo ON WriterRow(SeqNo)');
end;
destructor TWriterStore.Destroy;
begin
  FServer.Free;
  inherited Destroy;
end;
procedure TWriterStore.Report;
var V:RawUtf8; N:Int64;
begin
  FServer.DB.Execute('SELECT sqlite_version()',V); WriteLn('SQLITE_VERSION ',V);
  FServer.DB.Execute('SELECT sqlite_source_id()',V); WriteLn('SQLITE_SOURCE_ID ',V);
  FServer.DB.Execute('PRAGMA journal_mode',V); WriteLn('JOURNAL_MODE ',V);
  FServer.DB.Execute('PRAGMA synchronous',N); WriteLn('SYNCHRONOUS ',N);
end;
function TWriterStore.CommitRows(const Rows:TWriteRows; Count:Integer; Inject:Boolean):Int64;
var O:TOrmWriterRow; B:TRestBatch; IDs:TIDDynArray; I:Integer; Start,Stop:Int64;
begin
  Check((Count>0) and (Count<=Length(Rows)) and not FServer.DB.TransactionActive,'Invalid batch');
  O:=TOrmWriterRow.Create;
  B:=nil;
  try
    Check(FServer.Orm.TransactionBegin(TOrmWriterRow),'Begin failed');
    try
      B:=TRestBatch.Create(FServer.Orm,TOrmWriterRow,0,[boExtendedJson,boRollbackOnError]);
      for I:=0 to Count-1 do
      begin
        O.IDValue:=0;
        O.SeqNo:=Rows[I].SeqNo; O.Sensor:=Rows[I].Sensor; O.Amount:=Rows[I].Amount;
        Check(B.Add(O,True)=I,'Batch add failed');
      end;
      Check(FServer.Orm.BatchSend(B,IDs)=200,'BatchSend failed');
      Check(Length(IDs)=Count,'ID count mismatch');
      for I:=0 to Count-1 do Check(IDs[I]>0,'Invalid returned ID');
      Check(FServer.DB.TransactionActive,'Premature transaction end');
      if Inject then raise EInjectedRollback.Create('Injected rollback before second commit');
      QueryPerformanceMicroSeconds(Start);
      FServer.Orm.Commit(1,True);
      QueryPerformanceMicroSeconds(Stop);
      Check(not FServer.DB.TransactionActive,'Commit did not end transaction');
      Result:=Stop-Start;
    except
      FServer.Orm.RollBack;
      if FServer.DB.TransactionActive then raise Exception.Create('Rollback did not end transaction');
      raise;
    end;
  finally B.Free; O.Free end;
end;
end.
