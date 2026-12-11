program Lab53bRestMemoryStorage;
{$mode delphi}{$H+}
uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.test, lab.native.runner, mormot.core.base,
  mormot.orm.base, mormot.orm.core, mormot.orm.storage,
  mormot.rest.memserver, lab.restmemory.fixture;
type
  TMemoryTests = class(TSynTestCase)
  published
    procedure HashLookupAndCopies;
    procedure SingleFieldSearch;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Storage;
  end;
procedure TMemoryTests.HashLookupAndCopies;
var F: TMemoryFixture; A,B: TID; N: PtrInt; R: TOrmLabMemoryItem; IDs: TIDDynArray;
begin
  F := TMemoryFixture.Create;
  try
    A := F.Add('a', 10);
    B := F.Add('b', 20);
    F.Storage.StorageLock(False);
    try
      N := F.Storage.IDToIndex(B);
      Check(N >= 0);
      if N >= 0 then
      begin
        Check(F.Storage.Items[N].IDValue = B);
        Check(TOrmLabMemoryItem(F.Storage.Items[N]).Amount = 20, 'Resident field under lock');
      end;
    finally F.Storage.StorageUnlock end;
    R := TOrmLabMemoryItem(F.Storage.GetOne(A));
    try
      RequireMemory(R <> nil, 'GetOne');
      Check(R.Amount = 10);
      R.Amount := 77;
    finally R.Free end;
    R := TOrmLabMemoryItem(F.Storage.GetOne(A));
    try
      RequireMemory(R <> nil, 'GetOne after detached write');
      Check(R.Amount = 10);
    finally R.Free end;
    F.Storage.GetAllIDs(IDs);
    Check(Length(IDs) = 2);
    if Length(IDs) = 2 then
      Check(((IDs[0] = A) and (IDs[1] = B)) or
            ((IDs[0] = B) and (IDs[1] = A)), 'Exact ID set');
  finally F.Free end;
end;
procedure TMemoryTests.SingleFieldSearch;
var F: TMemoryFixture; A,B: TID; IDs: TIDDynArray; R: TOrmLabMemoryItem;
begin
  F := TMemoryFixture.Create;
  try
    A := F.Add('same', 1);
    B := F.Add('same', 2);
    F.Add('other', 3);
    Check(F.Storage.SearchCount('LabelText', 'same') = 2);
    Check(F.Storage.SearchField('LabelText', 'same', IDs));
    Check(Length(IDs) = 2);
    if Length(IDs) = 2 then
      Check(((IDs[0] = A) and (IDs[1] = B)) or
            ((IDs[0] = B) and (IDs[1] = A)), 'Exact matching IDs');
    Check(F.Storage.SearchCount('LabelText', 'missing') = 0);
    R := TOrmLabMemoryItem(F.Storage.SearchCopy('LabelText', 'other'));
    try
      RequireMemory(R <> nil, 'SearchCopy');
      Check(R.Amount = 3);
    finally R.Free end;
  finally F.Free end;
end;
procedure TLabSuite.Storage;
begin AddCase(TMemoryTests) end;
begin
  RunNativeSuite(TLabSuite, 'Lab 53B - memory storage');
end.
