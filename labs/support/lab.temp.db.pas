unit lab.temp.db;
{$mode delphi}{$H+}
interface
uses SysUtils;
type
  // Owns only a unique directory created by this object and known SQLite files.
  TLabTempDb = class
  private
    FDir,FPath: string;
  public
    constructor Create;
    destructor Destroy; override;
    function Cleanup: Boolean;
    property Path: string read FPath;
  end;
implementation
constructor TLabTempDb.Create;
var G:TGUID; D:string;
begin
  inherited Create;
  if CreateGUID(G)<>0 then raise Exception.Create('Cannot generate fixture identity');
  D:=IncludeTrailingPathDelimiter(GetTempDir(False))+'mormot-lab-'+GUIDToString(G);
  if not CreateDir(D) then raise Exception.Create('Cannot create private fixture directory');
  FDir:=D;
  FPath:=IncludeTrailingPathDelimiter(FDir)+'fixture.db';
end;
function TLabTempDb.Cleanup:Boolean;
const Suffixes:array[0..3] of string = ('','-wal','-shm','-journal');
var I:Integer; P:string;
begin
  Result:=True;
  if FDir='' then Exit;
  for I:=Low(Suffixes) to High(Suffixes) do begin
    P:=FPath+Suffixes[I];
    if FileExists(P) then
      if not DeleteFile(P) then Result:=False;
  end;
  if RemoveDir(FDir) then FDir:='' else Result:=False;
end;
destructor TLabTempDb.Destroy;
begin
  Cleanup;
  inherited Destroy;
end;
end.
