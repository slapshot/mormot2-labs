program Lab53aRestMemoryCrud;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, mormot.core.base,
  mormot.orm.base, mormot.orm.core, mormot.orm.storage,
  mormot.rest.memserver, lab.restmemory.fixture;
type
  TMemoryTests = class(TSynTestCase)
  published
    procedure CrudAndDetachedOwnership;
    procedure IndependentStores;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TMemoryTests.CrudAndDetachedOwnership;
var F: TMemoryFixture; R: TOrmLabMemoryItem; A,B: TID;
begin
  F := TMemoryFixture.Create;
  try
    A := F.Add('alpha', 10);
    B := F.Add('beta', 20);
    Check(A <> B, 'Distinct identities');
    Check(F.Storage.Count = 2, 'Storage count');
    R := TOrmLabMemoryItem.Create;
    try
      RequireMemory(F.Server.Orm.Retrieve(A, R), 'Retrieve alpha');
      Check(R.LabelText = 'alpha');
      Check(R.Amount = 10);
      R.Amount := 99;
      RequireMemory(F.Server.Orm.Retrieve(A, R), 'Retrieve again');
      Check(R.Amount = 10, 'Detached modification not persisted');
      R.Amount := 42;
      Check(F.Server.Orm.Update(R), 'Explicit update');
      RequireMemory(F.Server.Orm.Retrieve(A, R), 'Retrieve updated');
      Check(R.Amount = 42);
      Check(F.Server.Orm.Delete(TOrmLabMemoryItem, A), 'Delete alpha');
      Check(not F.Server.Orm.Retrieve(A, R), 'Deleted ID absent');
      RequireMemory(F.Server.Orm.Retrieve(B, R), 'Beta survives');
      Check(R.Amount = 20);
      Check(F.Storage.Count = 1);
    finally R.Free end;
  finally F.Free end;
end;
procedure TMemoryTests.IndependentStores;
var A,B: TMemoryFixture; ID: TID; R: TOrmLabMemoryItem;
begin
  A := TMemoryFixture.Create;
  try
    B := TMemoryFixture.Create;
    try
      ID := A.Add('one', 1);
      R := TOrmLabMemoryItem.Create;
      try
        Check(not B.Server.Orm.Retrieve(ID, R), 'Independent store');
        Check(B.Storage.Count = 0);
        Check(A.Storage.Count = 1);
      finally R.Free end;
    finally B.Free end;
  finally A.Free end;
end;
procedure TLabSuite.Storage;
begin AddCase(TMemoryTests) end;
begin
  RunNativeSuite(TLabSuite, 'Lab 53A - memory CRUD');
end.
