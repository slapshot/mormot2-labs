program BoundedFileReadTests;

{$mode delphi}{$H+}

uses
  cthreads, SysUtils, BaseUnix,
  mormot.core.os, mormot.core.test, lab.native.runner;

type
  TDescriptorTests = class(TSynTestCase)
  private
    FRoot: string;
    function Path(const Name: string): string;
    procedure RequireZero(Code: Integer; const Context: string);
    procedure Put(const Name: string; const Data: RawByteString);
    function OpenRead(const Name: string): Integer;
    procedure Remove(const Name: string);
  protected
    procedure MethodSetup; override;
    procedure MethodCleanUp; override;
    procedure CleanUp; override;
  published
    procedure ExactAndShortRead;
    procedure SizeIsNotEof;
    procedure DescriptorIdentity;
    procedure NoFollowAndNonBlocking;
  end;

  TDescriptorSuite = class(TSynTestsLogged)
  published
    procedure DescriptorContracts;
  end;

procedure TDescriptorTests.RequireZero(Code: Integer; const Context: string);
begin
  if Code <> 0 then
    raise Exception.CreateFmt('%s failed (errno=%d)', [Context, fpGetErrNo]);
end;

function TDescriptorTests.Path(const Name: string): string;
begin
  if FRoot = '' then
    raise Exception.Create('No owned fixture directory');
  Result := IncludeTrailingPathDelimiter(FRoot) + Name;
end;

procedure TDescriptorTests.Put(const Name: string; const Data: RawByteString);
begin
  if not mormot.core.os.FileFromString(Data, Path(Name)) then
    raise Exception.Create('Fixture write failed');
end;

function TDescriptorTests.OpenRead(const Name: string): Integer;
begin
  Result := fpOpen(PChar(Path(Name)), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if Result < 0 then
    raise Exception.CreateFmt('Fixture open failed (errno=%d)', [fpGetErrNo]);
end;

procedure TDescriptorTests.MethodSetup;
var
  ID: TGUID;
  Candidate: string;
begin
  inherited MethodSetup;
  if FRoot <> '' then
    raise Exception.Create('Previous fixture not released');
  RequireZero(CreateGUID(ID), 'CreateGUID');
  Candidate := IncludeTrailingPathDelimiter(SysUtils.GetCurrentDir) +
    'fixture-' + GUIDToString(ID);
  RequireZero(fpMkdir(PChar(Candidate), &700), 'mkdir');
  FRoot := Candidate;
end;

procedure TDescriptorTests.Remove(const Name: string);
begin
  if fpUnlink(PChar(Path(Name))) <> 0 then
    if fpGetErrNo <> ESysENOENT then
      raise Exception.Create('Fixture unlink failed: ' + Name);
end;

procedure TDescriptorTests.CleanUp;
begin
  if FRoot <> '' then
  begin
    Remove('data');
    Remove('old');
    Remove('link');
    Remove('fifo');
    RequireZero(fpRmdir(PChar(FRoot)), 'rmdir');
    FRoot := '';
  end;
  inherited CleanUp;
end;

procedure TDescriptorTests.MethodCleanUp;
begin
  CleanUp;
  inherited MethodCleanUp;
end;

procedure TDescriptorTests.ExactAndShortRead;
var
  FD: Integer;
  B: array[0..4] of Byte;
begin
  Put('data', 'ABCD');
  FD := OpenRead('data');
  try
    FillChar(B, SizeOf(B), $A5);
    Check(mormot.core.os.FileReadAll(FD, @B[0], 4), 'exact read succeeds');
    Check((B[0]=65) and (B[1]=66) and (B[2]=67) and (B[3]=68),
      'independent expected bytes');
    CheckEqual(Int64(B[4]), $A5, 'sentinel unchanged');
    CheckEqual(mormot.core.os.FileSeek64(FD, 0), 0, 'rewind');
    FillChar(B, SizeOf(B), $A5);
    Check(not mormot.core.os.FileReadAll(FD, @B[0], 5), 'short read fails');
    Check((B[0]=65) and (B[1]=66) and (B[2]=67) and (B[3]=68),
      'partial buffer is not rolled back');
    CheckEqual(Int64(B[4]), $A5, 'unread byte unchanged');
  finally
    fpClose(FD);
  end;
end;

procedure TDescriptorTests.SizeIsNotEof;
var
  FD: Integer;
  B: array[0..3] of Byte;
  Extra: Byte;
  W: Integer;
  X: Byte;
begin
  Put('data', 'ABCD');
  FD := OpenRead('data');
  try
    CheckEqual(mormot.core.os.FileSize(FD), 4, 'initial size');
    // Sequential deterministic growth between size observation and read.
    W := fpOpen(PChar(Path('data')), O_WRONLY or O_APPEND);
    if W < 0 then
      raise Exception.Create('Fixture append open failed');
    try
      X := 69;
      if fpWrite(W, X, 1) <> 1 then
        raise Exception.Create('Fixture append failed');
    finally
      fpClose(W);
    end;
    Check(mormot.core.os.FileReadAll(FD, @B[0], SizeOf(B)), 'prefix read');
    Check((B[0]=65) and (B[1]=66) and (B[2]=67) and (B[3]=68),
      'prefix exact bytes');
    CheckEqual(Int64(fpRead(FD, Extra, 1)), 1, 'extra byte exists');
    CheckEqual(Int64(Extra), 69, 'extra byte value');
    CheckEqual(Int64(fpRead(FD, Extra, 1)), 0, 'EOF after extra byte');
  finally
    fpClose(FD);
  end;
end;

procedure TDescriptorTests.DescriptorIdentity;
var
  FD: Integer;
  BeforeInfo, AfterInfo, NewInfo: BaseUnix.Stat;
  B: Byte;
begin
  Put('data', 'A');
  FD := OpenRead('data');
  try
    RequireZero(fpFStat(FD, BeforeInfo), 'fstat original');
    RequireZero(fpRename(PChar(Path('data')), PChar(Path('old'))), 'rename');
    Put('data', 'B');
    RequireZero(fpFStat(FD, AfterInfo), 'fstat retained descriptor');
    RequireZero(fpLStat(PChar(Path('data')), NewInfo), 'lstat replacement');
    Check((BeforeInfo.st_dev=AfterInfo.st_dev) and
      (BeforeInfo.st_ino=AfterInfo.st_ino), 'descriptor identity retained');
    Check((NewInfo.st_dev<>AfterInfo.st_dev) or
      (NewInfo.st_ino<>AfterInfo.st_ino), 'path now identifies another inode');
    Check(mormot.core.os.FileReadAll(FD, @B, 1), 'read retained inode');
    CheckEqual(Int64(B), 65, 'original byte');
    CheckEqual(mormot.core.os.StringFromFile(Path('data')), RawByteString('B'),
      'new path content');
  finally
    fpClose(FD);
  end;
end;

procedure TDescriptorTests.NoFollowAndNonBlocking;
var
  FD, Err: Integer;
  Info: BaseUnix.Stat;
begin
  Put('data', 'A');
  RequireZero(fpSymlink(PChar(Path('data')), PChar(Path('link'))), 'symlink');
  FD := fpOpen(PChar(Path('link')), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  Err := fpGetErrNo;
  if FD >= 0 then
    fpClose(FD);
  Check(FD < 0, 'final symlink rejected');
  CheckEqual(Int64(Err), ESysELOOP, 'Linux symlink errno');
  RequireZero(fpMkFifo(PChar(Path('fifo')), &600), 'mkfifo');
  FD := OpenRead('fifo');
  try
    RequireZero(fpFStat(FD, Info), 'fstat FIFO');
    Check(fpS_ISFIFO(Info.st_mode), 'nonblocking open does not certify regular file');
    Check(not fpS_ISREG(Info.st_mode), 'reject before reading');
  finally
    fpClose(FD);
  end;
end;

procedure TDescriptorSuite.DescriptorContracts;
begin
  AddCase(TDescriptorTests);
end;

begin
  RunNativeSuite(TDescriptorSuite, 'Lab 54B2 - Bounded file read');
end.
