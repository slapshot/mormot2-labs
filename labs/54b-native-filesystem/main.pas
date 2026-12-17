program NativeFilesystemTests;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, Classes, BaseUnix,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  TFilesystemTests = class(TSynTestCase)
  private
    FRoot: string;
    function Path(const Name: string): string;
    procedure RequireSuccess(Code: Integer; const Context: string);
    function Metadata(const Name: string): BaseUnix.Stat;
    procedure RemoveFile(const Name: string);
    procedure RemoveDir(const Name: string);
  protected
    procedure MethodSetup; override;
    procedure MethodCleanUp; override;
    procedure CleanUp; override;
  published
    procedure BinaryFile;
    procedure EmptyAndMissing;
    procedure PrivatePermissions;
    procedure LinkAndSpecialTypes;
  end;

  TFilesystemSuite = class(TSynTestsLogged)
  published
    procedure FilesystemContracts;
  end;

procedure TFilesystemTests.RequireSuccess(Code: Integer; const Context: string);
begin
  if Code <> 0 then
    raise Exception.CreateFmt('%s failed (errno=%d)', [Context, fpGetErrNo]);
end;

function TFilesystemTests.Path(const Name: string): string;
begin
  if FRoot = '' then
    raise Exception.Create('No owned fixture directory');
  Result := IncludeTrailingPathDelimiter(FRoot) + Name;
end;

function TFilesystemTests.Metadata(const Name: string): BaseUnix.Stat;
begin
  RequireSuccess(fpLStat(PChar(Path(Name)), Result), 'lstat ' + Name);
end;

procedure TFilesystemTests.MethodSetup;
var
  ID: TGUID;
  Candidate: string;
begin
  inherited MethodSetup;
  if FRoot <> '' then
    raise Exception.Create('Previous fixture not released');
  if CreateGUID(ID) <> 0 then
    raise Exception.Create('CreateGUID failed');
  Candidate := IncludeTrailingPathDelimiter(SysUtils.GetCurrentDir) +
    'fixture-' + GUIDToString(ID);
  RequireSuccess(fpMkdir(PChar(Candidate), &700), 'mkdir fixture');
  FRoot := Candidate;
end;

procedure TFilesystemTests.RemoveFile(const Name: string);
begin
  if fpUnlink(PChar(Path(Name))) <> 0 then
    if fpGetErrNo <> ESysENOENT then
      raise Exception.Create('unlink failed: ' + Name);
end;

procedure TFilesystemTests.RemoveDir(const Name: string);
begin
  if fpRmdir(PChar(Path(Name))) <> 0 then
    if fpGetErrNo <> ESysENOENT then
      raise Exception.Create('rmdir failed: ' + Name);
end;

procedure TFilesystemTests.CleanUp;
begin
  if FRoot <> '' then
  begin
    RemoveFile('link');
    RemoveFile('hard');
    RemoveFile('fifo');
    RemoveFile('target');
    RemoveFile('binary');
    RemoveFile('empty');
    RemoveDir('directory');
    RequireSuccess(fpRmdir(PChar(FRoot)), 'rmdir fixture');
    FRoot := '';
  end;
  inherited CleanUp;
end;

procedure TFilesystemTests.MethodCleanUp;
begin
  CleanUp;
  inherited MethodCleanUp;
end;

procedure TFilesystemTests.BinaryFile;
const
  Expected: array[0..3] of Byte = (65, 0, 255, 10);
var
  Data, ReadBack: RawByteString;
  Stream: TFileStream;
  Bytes: array[0..3] of Byte;
begin
  SetLength(Data, SizeOf(Expected));
  Move(Expected, Data[1], SizeOf(Expected));
  if not Check(mormot.core.os.FileFromString(Data, Path('binary')),
    'native write') then
    Exit;
  CheckEqual(mormot.core.os.FileSize(Path('binary')), 4, 'native size');
  Stream := TFileStream.Create(Path('binary'), fmOpenRead);
  try
    CheckEqual(Stream.Size, 4, 'independent size');
    Stream.ReadBuffer(Bytes, SizeOf(Bytes));
    Check(CompareMem(@Bytes[0], @Expected[0], SizeOf(Expected)),
      'independent byte comparison');
  finally
    Stream.Free;
  end;
  ReadBack := mormot.core.os.StringFromFile(Path('binary'));
  if Length(ReadBack) <> 4 then
    Check(False, 'native read exact bytes')
  else
    Check(CompareMem(Pointer(ReadBack), @Expected[0], SizeOf(Expected)),
      'native read exact bytes');
end;

procedure TFilesystemTests.EmptyAndMissing;
begin
  if not Check(mormot.core.os.FileFromString('', Path('empty')),
    'create empty') then
    Exit;
  CheckEqual(Length(mormot.core.os.StringFromFile(Path('empty'))), 0,
    'empty content');
  CheckEqual(Length(mormot.core.os.StringFromFile(Path('missing'))), 0,
    'missing also returns empty');
  Check(not mormot.core.os.FileExists(Path('missing')), 'missing path');
end;

procedure TFilesystemTests.PrivatePermissions;
var
  Info: BaseUnix.Stat;
begin
  if not mormot.core.os.FileFromString('synthetic', Path('target')) then
    raise Exception.Create('fixture write failed');
  RequireSuccess(fpLStat(PChar(FRoot), Info), 'lstat fixture root');
  CheckEqual(Int64(Info.st_mode and &777), &700, 'private directory');
  RequireSuccess(fpChmod(PChar(Path('target')), &600), 'chmod 600');
  Info := Metadata('target');
  CheckEqual(Int64(Info.st_mode and &777), &600, 'private read/write');
  RequireSuccess(fpChmod(PChar(Path('target')), &400), 'chmod 400');
  Info := Metadata('target');
  CheckEqual(Int64(Info.st_mode and &777), &400, 'owner read only');
  RequireSuccess(fpChmod(PChar(Path('target')), &644), 'chmod 644');
  Info := Metadata('target');
  CheckEqual(Int64(Info.st_mode and &777), &644, 'group/other readable');
end;

procedure TFilesystemTests.LinkAndSpecialTypes;
var
  TargetInfo, HardInfo, Info: BaseUnix.Stat;
begin
  if not mormot.core.os.FileFromString('synthetic', Path('target')) then
    raise Exception.Create('fixture write failed');
  RequireSuccess(fpSymlink(PChar(Path('target')), PChar(Path('link'))),
    'symlink');
  Info := Metadata('link');
  Check(fpS_ISLNK(Info.st_mode), 'lstat observes symlink');
  RequireSuccess(fpLink(PChar(Path('target')), PChar(Path('hard'))), 'link');
  HardInfo := Metadata('hard');
  TargetInfo := Metadata('target');
  Check(fpS_ISREG(HardInfo.st_mode), 'hard link is regular');
  Check((HardInfo.st_dev = TargetInfo.st_dev) and
    (HardInfo.st_ino = TargetInfo.st_ino), 'same device and inode');
  CheckEqual(Int64(TargetInfo.st_nlink), 2, 'two hard links');
  RequireSuccess(fpMkFifo(PChar(Path('fifo')), &600), 'mkfifo');
  Info := Metadata('fifo');
  Check(fpS_ISFIFO(Info.st_mode), 'FIFO without opening it');
  Check(mormot.core.os.FileExists(Path('fifo')),
    'FileExists is not a regular-file predicate');
  RequireSuccess(fpMkdir(PChar(Path('directory')), &700), 'mkdir');
  Info := Metadata('directory');
  Check(fpS_ISDIR(Info.st_mode), 'directory');
end;

procedure TFilesystemSuite.FilesystemContracts;
begin
  AddCase(TFilesystemTests);
end;

begin
  RunNativeSuite(TFilesystemSuite, 'Lab 54B - Native filesystem');
end.
