program Lab53dRestMemorySnapshot;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, mormot.core.base,
  mormot.orm.base, mormot.orm.core, mormot.orm.storage,
  mormot.rest.memserver, lab.restmemory.fixture, lab.temp.db;
type
  TMemoryTests = class(TSynTestCase)
  private
    procedure FileRoundTrip(Binary: Boolean);
  published
    procedure JsonAndBinaryBuffers;
    procedure JsonFile;
    procedure BinaryFile;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TMemoryTests.JsonAndBinaryBuffers;
var A,B: TMemoryFixture; ID: TID; J: RawUtf8; Data: RawByteString; R: TOrmLabMemoryItem;
  procedure Verify;
  begin
    Check(B.Storage.Count = 1);
    RequireMemory(B.Server.Orm.Retrieve(ID, R), 'Snapshot retrieve');
    Check(R.LabelText = 'caf'#$C3#$A9+' "'+#10);
    Check(R.Amount = 3000000001);
  end;
begin
  A := TMemoryFixture.Create;
  try
    B := TMemoryFixture.Create;
    try
      ID := A.Add('caf'#$C3#$A9+' "'+#10, 3000000001);
      R := TOrmLabMemoryItem.Create;
      try
        J := A.Storage.SaveToJson(True);
        Check(J <> '');
        B.Storage.LoadFromJson(J);
        Verify;
        B.Storage.DropValues(False);
        Data := A.Storage.SaveToBinary;
        Check(Data <> '');
        RequireMemory(B.Storage.LoadFromBinary(Data), 'Binary load');
        Verify;
        Check(not B.Storage.LoadFromBinary('invalid'), 'Reject invalid binary');
      finally R.Free end;
    finally B.Free end;
  finally A.Free end;
end;
procedure TMemoryTests.FileRoundTrip(Binary: Boolean);
var Tmp: TLabTempDb; M: TOrmModel; S: TRestServerFullMemory; R: TOrmLabMemoryItem; ID: TID;
begin
  Tmp := TLabTempDb.Create;
  try
    M := TOrmModel.Create([TOrmLabMemoryItem]);
    try
      S := TRestServerFullMemory.Create(M, Tmp.Path, Binary, False);
      try
        R := TOrmLabMemoryItem.Create;
        try
          R.LabelText := 'snapshot';
          R.Amount := 42;
          ID := S.Orm.Add(R, True);
          RequireMemory(ID > 0, 'Snapshot insert');
          (S.OrmInstance as TRestOrmServerFullMemory).UpdateToFile;
          Check(FileExists(Tmp.Path), 'Explicit snapshot written');
        finally R.Free end;
      finally S.Free end;
      S := TRestServerFullMemory.Create(M, Tmp.Path, Binary, False);
      try
        R := TOrmLabMemoryItem.Create;
        try
          RequireMemory(S.Orm.Retrieve(ID, R), 'Reopened snapshot');
          Check(R.LabelText = 'snapshot');
          Check(R.Amount = 42);
          Check(S.Orm.TableRowCount(TOrmLabMemoryItem) = 1);
        finally R.Free end;
      finally S.Free end;
    finally M.Free end;
    Check(Tmp.Cleanup, 'Fixture removed');
  finally Tmp.Free end;
end;
procedure TMemoryTests.JsonFile;
begin FileRoundTrip(False) end;
procedure TMemoryTests.BinaryFile;
begin FileRoundTrip(True) end;
procedure TLabSuite.Storage;
begin AddCase(TMemoryTests) end;
begin
  RunNativeSuite(TLabSuite, 'Lab 53D - snapshot roundtrip');
end.
