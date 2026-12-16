// Included only by the C5-03 correctness build of Lab 53E.
type
  TOrmLabIndexed = class(TOrm)
  private
    FKeyName: RawUtf8;
    FLeftVal, FRightVal: Int64;
    FPayload: RawBlob;
  public
    TrackedFields: TFieldBits;
  published
    property KeyName: RawUtf8 read FKeyName write FKeyName stored AS_UNIQUE;
    property LeftVal: Int64 read FLeftVal write FLeftVal;
    property RightVal: Int64 read FRightVal write FRightVal;
    property Payload: RawBlob read FPayload write FPayload;
  end;

  TC5HardeningTests = class(TSynTestCase)
  private
    FSource: TRestStorageInMemory; // borrowed during a synchronous callback
    FTable, FAction, FHits, FBlocked: Integer;
    procedure DuringCapture(Sender: TObject);
    procedure ProbeCapture(Dense: Boolean);
  published
    procedure FieldAndIdentity;
    procedure UniqueReplacement;
    procedure LoadAndReset;
    procedure SparseAndDenseCallbacks;
    procedure SeededWire;
    {$ifdef RESTMEMORY_FAULTS}
    procedure AllocationBoundaries;
    {$endif}
  end;
  TC5HardeningSuite = class(TSynTests)
  published
    procedure Reproduction;
  end;

procedure TC5HardeningSuite.Reproduction;
begin
  AddCase(TC5HardeningTests);
end;

procedure TC5HardeningTests.FieldAndIdentity;
var
  F: TRetryFixture;
  S: TRestStorageInMemory;
  T, I, P: Integer;
  IDs: TIDDynArray;
  R: TOrmLabMemoryItem;
  Scan, Enabled, Raised: Boolean;
begin
  F := TRetryFixture.Create;
  try
    S := F.Memory.Storage;
    T := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    Enabled := GetEnvironmentVariable('RESTMEMORY_DIRTY_INDEX')='1';
    Check(S.TrackChangesDirtyIndexState(P, Scan)=Enabled, 'Requested mode');
    Raised := False;
    try
      S.TrackChanges(Pointer(PtrUInt(TOrmLabMemoryItem.InstanceSize)-1), F.Target.Orm);
    except
      on E: ERestStorage do Raised := True;
    end;
    Check(Raised, 'Entire mask must fit in the instance');
    for I := 1 to 5 do
      RequireMemory(F.Memory.Add('group', I)=I, 'Seed IDs');
    RequireMemory(S.TrackChangesAndFlush, 'Seed');
    Check(S.EngineUpdateField(T, 'Amount', '40', 'ID', '2'), 'WHERE ID');
    Check(S.TrackChangesAndFlush, 'Flush WHERE ID alone');
    Check(F.SqlCount('ID=2 AND Amount=40')=1, 'Destination property by ID');
    Check(S.EngineUpdateField(T, 'Amount', '41', 'LabelText', 'group'), 'Multi-match');
    Check(S.TrackChangesAndFlush, 'Flush WHERE different column');
    Check(F.SqlCount('Amount=41')=5, 'All matching rows');
    Check(S.EngineUpdateFieldIncrement(T, 2, 'Amount', 2), 'Increment');
    Check(S.EngineUpdate(T, 3, '{"RowID":700,"Amount":99}'), 'JSON address');
    Check(S.TrackChangesAndFlush, 'Increment and immutable ID');
    Check(F.SqlCount('ID=2 AND Amount=43')=1, 'Increment sent');
    Check(F.SqlCount('ID=3 AND Amount=99')=1, 'Address wins');
    S.StorageLock(False);
    try
      Check((S.IDToIndex(700)<0) and (S.IDToIndex(3)=2), 'Source ID hash');
    finally
      S.StorageUnlock;
    end;
    R := TOrmLabMemoryItem(S.GetOne(3));
    try
      RequireMemory(R<>nil, 'Copy');
      R.Amount := 100;
      Check(S.UpdateOne(R, ALL_FIELDS, ''), 'Full field update');
    finally
      R.Free;
    end;
    Check(S.TrackChangesAndFlush, 'Full mask must not emit a second insert');
    Check(F.SqlCount('ID=3 AND Amount=100')=1, 'Full update SQL');
    SetLength(IDs, 2);
    IDs[0] := 5;
    IDs[1] := 999;
    Check(not S.EngineDeleteWhere(T, '', IDs), 'Missing ID aborts before deletion');
    Check(F.Memory.Add('tail', 6)=6, 'Failed bulk delete kept max ID');
    RequireMemory(S.TrackChangesAndFlush, 'Tail insert');
    SetLength(IDs, 3);
    IDs[0] := 4;
    IDs[1] := 2;
    IDs[2] := 2;
    Check(S.EngineDeleteWhere(T, '', IDs), 'Repeated bulk ID');
    Check(S.TrackChangesAndFlush, 'Bulk flush');
    Check((F.SqlCount=4) and (F.SqlCount('ID IN (1,3,5,6)')=4), 'Exact survivors');
  finally
    F.Free;
  end;
end;

procedure TC5HardeningTests.UniqueReplacement;
var
  Source: TRestServerFullMemory;
  Target: TRejectDeleteServer;
  Engine: TRejectDeleteOrm;
  S: TRestStorageInMemory;
  R: TOrmLabIndexed;
  V: TSqlVarDynArray;
  KeyText: RawUtf8;
  Bytes: RawBlob;
  T: Integer;
  {$ifdef RESTMEMORY_FAULTS}
  Raised: Boolean;
  {$endif}
  procedure Verify(const Predicate: RawUtf8);
  var N: Int64;
  begin
    Engine.DB.Execute('SELECT count(*) FROM LabIndexed WHERE '+Predicate, N);
    Check(N=1, 'Exact SQL row');
  end;
  procedure KeyIs(const Name: RawUtf8; ID: TID);
  var Pos: Integer;
  begin
    S.StorageLock(False);
    try
      Pos := S.SearchIndex('KeyName', Name);
      if ID=0 then
        Check(Pos<0, 'Old key released')
      else
        Check((Pos>=0) and (S.ID[Pos]=ID), 'Unique lookup by current key');
    finally
      S.StorageUnlock;
    end;
  end;
begin
  Source := nil;
  Target := nil;
  R := nil;
  try
    Target := TRejectDeleteServer.CreateWithOwnModel([TOrmLabIndexed], False);
    Target.LogClass := TSynLog.Void;
    Target.Server.CreateMissingTables;
    Engine := Target.OrmInstance as TRejectDeleteOrm;
    Source := TRestServerFullMemory.CreateWithOwnModel([TOrmLabIndexed], False);
    Source.LogClass := TSynLog.Void;
    Source.Server.CreateMissingTables;
    S := (Source.OrmInstance as TRestOrmServerFullMemory).GetStorage(TOrmLabIndexed);
    T := Source.Model.GetTableIndexExisting(TOrmLabIndexed);
    S.TrackChanges(@TOrmLabIndexed(nil).TrackedFields, Target.Orm);
    MaybeEnableDirtyIndex(S);
    RequireMemory(S.EngineAdd(T, '{"ID":1,"KeyName":"red","LeftVal":1}')=1, 'Red');
    RequireMemory(S.EngineAdd(T, '{"ID":2,"KeyName":"blue"}')=2, 'Blue');
    Check(S.EngineUpdate(T, 1, '{"RightVal":7}'), 'Replace before flush');
    SetLength(V, 4);
    KeyText := 'navy';
    Bytes := 'abc';
    V[0].VType := ftUtf8;
    V[0].VText := Pointer(KeyText);
    V[1].VType := ftInt64;
    V[1].VInt64 := 21;
    V[2].VType := ftInt64;
    V[2].VInt64 := 22;
    V[3].VType := ftBlob;
    V[3].VBlob := Pointer(Bytes);
    V[3].VBlobLen := Length(Bytes);
    Check(S.UpdateOne(2, V), 'Replace via SQL vars before first flush');
    RequireMemory(S.TrackChangesAndFlush, 'Both pending inserts survive');
    Verify('ID=1 AND KeyName=''red'' AND LeftVal=1 AND RightVal=7');
    Verify('ID=2 AND KeyName=''navy'' AND LeftVal=21 AND RightVal=22 AND hex(Payload)=''616263''');
    KeyIs('blue', 0);
    KeyIs('navy', 2);
    Check(S.EngineUpdate(T, 1, '{"LeftVal":11}'), 'First partial');
    Check(S.EngineUpdate(T, 1, '{"RightVal":12}'), 'Second partial');
    Check(not S.EngineUpdate(T, 1, '{"KeyName":"navy"}'), 'Collision');
    {$ifdef RESTMEMORY_FAULTS}
    S.TrackingFault := tfUniqueRehash;
    Raised := False;
    try
      S.EngineUpdate(T, 1, '{"KeyName":"discard"}');
    except
      on E: EOutOfMemory do Raised := True;
    end;
    Check(Raised and (S.TrackingFault=tfNone), 'Rehash fault reached');
    KeyIs('discard', 0);
    KeyIs('red', 1);
    {$endif}
    Check(S.EngineUpdate(T, 1, '{"ID":99,"KeyName":"green"}'), 'Rename');
    KeyIs('green', 1);
    KeyIs('red', 0);
    Check(S.TrackChangesAndFlush, 'Mask union over three replacements');
    Verify('ID=1 AND KeyName=''green'' AND LeftVal=11 AND RightVal=12');
    R := TOrmLabIndexed(S.GetOne(1));
    RequireMemory(R<>nil, 'Unique row copy');
    R.KeyName := 'yellow';
    Check(S.UpdateOne(R, R.OrmProps.FieldBitsFromCsv('KeyName'), ''), 'Field-copy rename');
    KeyIs('yellow', 1);
    KeyIs('green', 0);
    Check(S.EngineUpdateBlob(T, 1, R.OrmProps.BlobFields[0].PropInfo, 'XYZ'), 'One BLOB');
    Check(S.TrackChangesAndFlush, 'Flush changed key and BLOB');
    Verify('ID=1 AND KeyName=''yellow'' AND hex(Payload)=''58595A''');
    R.Payload := 'X'#0'Z';
    Check(S.UpdateBlobFields(R), 'All BLOBs');
    Check(S.TrackChangesAndFlush, 'BLOB-only flush');
    Verify('ID=1 AND hex(Payload)=''58005A''');
    Check(S.EngineDelete(T, 1), 'Delete renamed key');
    Check(S.TrackChangesAndFlush, 'Delete flush');
    KeyIs('yellow', 0);
    KeyIs('navy', 2);
    Verify('ID=2 AND KeyName=''navy''');
  finally
    R.Free;
    Source.Free;
    Target.Free;
  end;
end;

procedure TC5HardeningTests.LoadAndReset;
var
  F: TRetryFixture;
  S: TRestStorageInMemory;
  Json: RawUtf8;
  BinaryData: RawByteString;
  T, P, Calls: Integer;
  Scan, Enabled, Raised: Boolean;
begin
  F := TRetryFixture.Create;
  try
    S := F.Memory.Storage;
    T := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    Enabled := S.TrackChangesDirtyIndexState(P, Scan);
    RequireMemory(S.EngineAdd(T, '{"ID":40,"LabelText":"late","Amount":4}')=40, 'High ID');
    RequireMemory(S.EngineAdd(T, '{"ID":9,"LabelText":"early","Amount":1}')=9, 'Low ID');
    RequireMemory(S.TrackChangesAndFlush, 'Seed');
    Json := S.SaveToJson(True);
    Calls := F.Orm.BatchCalls;
    S.LoadFromJson(Json);
    Check(S.Count=2, 'JSON replacement');
    Check((S.TrackChangesDirtyIndexState(P, Scan)=Enabled) and (Scan=Enabled) and
      (P=0), 'JSON invalidates prior slots');
    Check(S.TrackChangesAndFlush and (Calls=F.Orm.BatchCalls), 'Load does not insert');
    Check(S.EngineUpdate(T, 40, '{"Amount":5}'), 'Update loaded row');
    Check(S.TrackChangesAndFlush and (F.SqlCount('ID=40 AND Amount=5')=1), 'JSON SQL');
    BinaryData := S.SaveToBinary;
    S.DropValues(False);
    Check(S.Count=0, 'Source reset');
    Check(S.TrackChangesAndFlush and (F.SqlCount=2), 'No synthetic deletes');
    Check(S.LoadFromBinary(BinaryData) and (S.Count=2), 'Binary restore');
    Check((S.TrackChangesDirtyIndexState(P, Scan)=Enabled) and (Scan=Enabled) and
      (P=0), 'Binary restore invalidates slots');
    Check(S.EngineUpdate(T, 9, '{"Amount":6}'), 'Update before rescan');
    Check(S.TrackChangesAndFlush and (F.SqlCount('ID=9 AND Amount=6')=1), 'Binary SQL');
    Check(S.EngineUpdate(T, 9, '{"Amount":7}'), 'Pending before toggle');
    S.TrackChangesUseDirtyIndex(False);
    S.TrackChangesUseDirtyIndex(True);
    Check(S.TrackChangesAndFlush and (F.SqlCount('ID=9 AND Amount=7')=1), 'Rescan after toggle');
    S.TrackChanges(nil, nil);
    Raised := False;
    try
      S.TrackChangesUseDirtyIndex(True);
    except
      on E: ERestStorage do Raised := True;
    end;
    Check(Raised, 'Cannot enable while untracked');
    S.TrackChanges(@TOrmLabMemoryItem(nil).TrackedFields, F.Target.Orm);
    Check(not S.TrackChangesDirtyIndexState(P, Scan), 'Scan by default');
  finally
    F.Free;
  end;
end;

procedure TC5HardeningTests.DuringCapture(Sender: TObject);
var
  R: TOrmLabMemoryItem;
  Fields: TFieldBits;
begin
  Inc(FHits);
  if FHits<>1 then
    Exit;
  try
    case FAction of
      0: FSource.EngineDelete(FTable, 1);
      1: FSource.EngineUpdateField(FTable, 'Amount', '888', 'ID', '1');
      2: FSource.EngineUpdateFieldIncrement(FTable, 1, 'Amount', 1);
      3: FSource.DropValues(False);
      4: FSource.EngineAdd(FTable, '{"ID":500,"Amount":1}');
      5: FSource.EngineUpdate(FTable, 1, '{"Amount":888}');
      6: FSource.LoadFromJson('[]');
      7: begin
        // The application already edited a clean prefix row before notifying.
        // Capture must abort without losing the new bit or clearing old bits.
        FSource.StorageLock(True);
        try
          R := TOrmLabMemoryItem(FSource.Items[FSource.IDToIndex(1)]);
          R.Amount := 999;
          ExpectedAmountMask(Fields);
          FSource.TrackChangeUpdated(R, Fields);
        finally
          FSource.StorageUnlock;
        end;
      end;
    end;
  except
    on E: ERestStorage do
      Inc(FBlocked); // deliberately swallow it to test the publication guard
  end;
end;

procedure TC5HardeningTests.ProbeCapture(Dense: Boolean);
var
  F: TRetryFixture;
  I, A, LastID, Calls, P: Integer;
  Data: RawUtf8;
  Gen: Int64;
  Scan, Enabled: Boolean;
begin
  F := TRetryFixture.Create;
  try
    FSource := F.Memory.Storage;
    FTable := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    for I := 1 to 96 do
      RequireMemory(F.Memory.Add('seed', I)=I, 'Seed IDs');
    RequireMemory(FSource.TrackChangesAndFlush, 'Seed');
    if Dense then LastID := 80 else LastID := 2;
    for A := 0 to 7 do
    begin
      FAction := A;
      FHits := 0;
      FBlocked := 0;
      for I := 2 to LastID do
        RequireMemory(FSource.EngineUpdate(FTable, I,
          '{"Amount":'+Int64ToUtf8(1000+A)+'}'), 'Prepare updates');
      Enabled := FSource.TrackChangesDirtyIndexState(P, Scan);
      Check(Scan=(Enabled and Dense), 'Capture path');
      Calls := F.Orm.BatchCalls;
      F.Orm.OnCaptureUpdate := DuringCapture;
      try
        Check(not FSource.TrackChangesAndFlush, 'Abort unsafe capture');
      finally
        F.Orm.OnCaptureUpdate := nil;
      end;
      Check((FHits=1) and (FBlocked=Ord(A<>7)), 'Callback reached and handled');
      Check((FSource.Count=96) and (F.Orm.BatchCalls=Calls), 'No send or structural change');
      Check(not FSource.TrackChangesUnresolved(Data, Gen), 'No publication');
      Check(F.SqlCount('ID=1 AND Amount=1')=1, 'No early SQL');
      RequireMemory(FSource.TrackChangesAndFlush, 'Retry after capture');
      Check(F.SqlCount('ID BETWEEN 2 AND '+Int64ToUtf8(LastID)+
        ' AND Amount='+Int64ToUtf8(1000+A))=LastID-1, 'All prior changes preserved');
      if A=7 then
        Check(F.SqlCount('ID=1 AND Amount=999')=1, 'Reported direct edit preserved')
      else
        Check(F.SqlCount('ID=1 AND Amount=1')=1, 'Rejected write has no effect');
      Check(FSource.TrackChangesAndFlush and (F.Orm.BatchCalls=Calls+1), 'Idle');
    end;
  finally
    FSource := nil;
    F.Free;
  end;
end;

procedure TC5HardeningTests.SparseAndDenseCallbacks;
begin
  ProbeCapture(False);
  ProbeCapture(True);
end;

procedure TC5HardeningTests.SeededWire;
const
  Rows = 128;
  Seeds: array[0..3] of Cardinal = (19331, 160326, 8675309, 31415926);
var
  A, B: TRetryFixture;
  Amounts: array[1..Rows] of Int64;
  State: UInt64;
  T, I, J, ID, Kind, Epoch, SeedIndex, P, Calls: Integer;
  GA, GB, NewAmount: Int64;
  DA, DB, Predicate: RawUtf8;
  Scan: Boolean;
  function Pick(Limit: Integer): Integer;
  begin
    State := (State*1664525+1013904223) and $ffffffff;
    Result := (State shr 8) mod UInt64(Limit);
  end;
  procedure Apply(S: TRestStorageInMemory; Op, RowID: Integer; Value: Int64);
  var
    R: TOrmLabMemoryItem;
    Mask: TFieldBits;
    IdText, ValueText: RawUtf8;
  begin
    IdText := Int64ToUtf8(RowID);
    ValueText := Int64ToUtf8(Value);
    case Op of
      0: RequireMemory(S.EngineUpdate(T, RowID, '{"Amount":'+ValueText+'}'), 'JSON');
      1: RequireMemory(S.EngineUpdateField(T, 'Amount', ValueText, 'ID', IdText), 'Field');
      2: RequireMemory(S.EngineUpdateFieldIncrement(T, RowID, 'Amount',
           Value-Amounts[RowID]), 'Increment');
      3: begin
        RequireMemory(S.EngineDelete(T, RowID), 'Delete before reuse');
        RequireMemory(S.EngineAdd(T, '{"ID":'+IdText+',"LabelText":"r'+IdText+
          '","Amount":'+ValueText+'}')=RowID, 'Force reused ID at tail');
      end;
      4: begin
        S.StorageLock(True);
        try
          R := TOrmLabMemoryItem(S.Items[S.IDToIndex(RowID)]);
          R.Amount := Value;
          ExpectedAmountMask(Mask);
          S.TrackChangeUpdated(R, Mask);
        finally
          S.StorageUnlock;
        end;
      end;
    end;
  end;
begin
  A := nil;
  B := nil;
  try
    A := TRetryFixture.Create;
    B := TRetryFixture.Create;
    T := A.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    RequireMemory(T=B.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem), 'Tables');
    A.Memory.Storage.TrackChangesUseDirtyIndex(False);
    B.Memory.Storage.TrackChangesUseDirtyIndex(True);
    for I := 1 to Rows do
    begin
      Amounts[I] := I;
      RequireMemory(A.Memory.Add('r'+Int64ToUtf8(I), I)=I, 'Seed scan');
      RequireMemory(B.Memory.Add('r'+Int64ToUtf8(I), I)=I, 'Seed index');
    end;
    RequireMemory(A.Memory.Storage.TrackChangesAndFlush, 'Seed A');
    RequireMemory(B.Memory.Storage.TrackChangesAndFlush, 'Seed B');
    for SeedIndex := 0 to High(Seeds) do
    begin
      State := Seeds[SeedIndex];
      for Epoch := 0 to 7 do
      begin
        // A guaranteed density transition, then mixed writes and slot movement.
        if Odd(Epoch) then
          for I := 1 to 72 do
          begin
            NewAmount := Amounts[I]+1;
            Apply(A.Memory.Storage, 0, I, NewAmount);
            Apply(B.Memory.Storage, 0, I, NewAmount);
            Amounts[I] := NewAmount;
          end;
        for J := 1 to 32 do
        begin
          ID := 1+Pick(Rows);
          Kind := Pick(5);
          NewAmount := 10000+Pick(900000);
          Apply(A.Memory.Storage, Kind, ID, NewAmount);
          Apply(B.Memory.Storage, Kind, ID, NewAmount);
          Amounts[ID] := NewAmount;
        end;
        Check(B.Memory.Storage.TrackChangesDirtyIndexState(P, Scan) and
          (Scan=Odd(Epoch)), 'Natural fallback selection');
        A.Orm.Reject := True;
        B.Orm.Reject := True;
        Calls := A.Orm.RejectCalls;
        Check(not A.Memory.Storage.TrackChangesAndFlush, 'Reject A');
        Check(not B.Memory.Storage.TrackChangesAndFlush, 'Reject B');
        RequireMemory((A.Orm.RejectCalls=Calls+1) and (B.Orm.RejectCalls=Calls+1),
          'Both destinations rejected before SQL');
        RequireMemory(A.Memory.Storage.TrackChangesUnresolved(DA, GA), 'Snapshot A');
        RequireMemory(B.Memory.Storage.TrackChangesUnresolved(DB, GB), 'Snapshot B');
        Check((DA<>'') and (DA=DB), 'Exact wire and operation order');
        RequireMemory(A.Memory.Storage.TrackChangesResolve(GA, False), 'Resolve A');
        RequireMemory(B.Memory.Storage.TrackChangesResolve(GB, False), 'Resolve B');
        A.Orm.Reject := False;
        B.Orm.Reject := False;
        Check(A.Memory.Storage.TrackChangesAndFlush, 'Replay A');
        Check(B.Memory.Storage.TrackChangesAndFlush, 'Replay B');
        Check((A.SqlCount=Rows) and (B.SqlCount=Rows), 'Exact cardinalities');
        for I := 1 to Rows do
        begin
          Predicate := 'ID='+Int64ToUtf8(I)+' AND LabelText=(''r'' || ID) AND Amount='+
            Int64ToUtf8(Amounts[I]);
          Check((A.SqlCount(Predicate)=1) and (B.SqlCount(Predicate)=1), 'Independent row model');
        end;
        WriteLn('C503_WIRE seed=', Seeds[SeedIndex], ' epoch=', Epoch,
          ' scan=', Ord(Scan), ' bytes=', Length(DA));
        Flush(Output);
      end;
    end;
  finally
    B.Free;
    A.Free;
  end;
end;

{$ifdef RESTMEMORY_FAULTS}
procedure TC5HardeningTests.AllocationBoundaries;
var
  F: TRetryFixture;
  S: TRestStorageInMemory;
  T, I, P, Calls: Integer;
  Scan, Raised: Boolean;
  Data, Saved: RawUtf8;
  Gen, OldGen: Int64;
  procedure AbortCapture(Point: TTrackingFault);
  begin
    S.TrackingFault := Point;
    Check(not S.TrackChangesAndFlush, 'Injected capture error');
    Check(S.TrackingFault=tfNone, 'Exact boundary reached');
    Check(not S.TrackChangesUnresolved(Data, Gen), 'Nothing published');
    Check((F.Orm.BatchCalls=Calls) and (F.SqlCount('Amount=ID')=5), 'SQL unchanged');
  end;
begin
  F := TRetryFixture.Create;
  try
    S := F.Memory.Storage;
    S.TrackChangesUseDirtyIndex(True);
    T := F.Memory.Server.Model.GetTableIndexExisting(TOrmLabMemoryItem);
    // Let four registrations fill the initial AddInt64 allocation.
    for I := 1 to 4 do
      RequireMemory(F.Memory.Add('old', I)=I, 'Register');
    S.TrackingFault := tfRegister;
    RequireMemory(F.Memory.Add('old', 5)=5, 'Fifth Add survives growth failure');
    Check((S.TrackingFault=tfNone) and S.TrackChangesDirtyIndexState(P, Scan)
      and Scan, 'Fallback on allocation failure');
    RequireMemory(S.TrackChangesAndFlush, 'Fallback seed');
    Check((F.SqlCount=5) and (F.SqlCount('Amount=ID')=5), 'Five inserts');
    S.TrackingFault := tfDeleteReserve;
    Raised := False;
    try
      S.EngineDelete(T, 5);
    except
      on E: EOutOfMemory do Raised := True;
    end;
    Check(Raised and (S.TrackingFault=tfNone) and (S.Count=5), 'Reservation before removal');
    RequireMemory(S.EngineDelete(T, 5), 'Retry deletion');
    RequireMemory(S.EngineUpdate(T, 3, '{"Amount":31}'), 'Pending update');
    RequireMemory(F.Memory.Add('new', 50)=5, 'Reuse maximum');
    Calls := F.Orm.BatchCalls;
    AbortCapture(tfSlots);
    AbortCapture(tfExpected);
    AbortCapture(tfPrepare);
    Check(S.TrackChangesDirtyIndexState(P, Scan) and (P=2) and not Scan, 'Still sparse');
    S.TrackChangesUseDirtyIndex(False);
    S.TrackChangesUseDirtyIndex(True);
    AbortCapture(tfGrow);
    AbortCapture(tfPrepare);
    Check(S.TrackChangesDirtyIndexState(P, Scan) and Scan, 'Still fallback');
    S.TrackingFault := tfWire;
    Check(not S.TrackChangesAndFlush, 'Wire allocation fails after publication');
    RequireMemory((S.TrackingFault=tfNone) and S.TrackChangesUnresolved(Saved, OldGen),
      'Published batch retained');
    Check((F.Orm.BatchCalls=Calls) and (F.SqlCount('Amount=ID')=5), 'No send');
    Check(not S.TrackChangesAndFlush, 'No automatic replay');
    RequireMemory(S.TrackChangesResolve(OldGen, False), 'Proved no send');
    S.TrackingFault := tfWire;
    Check(not S.TrackChangesAndFlush, 'Second failed wire copy');
    RequireMemory((S.TrackingFault=tfNone) and S.TrackChangesUnresolved(Data, Gen),
      'Replay retained');
    Check((Data=Saved) and (Gen<>OldGen), 'Exact bytes and fresh token');
    Check(not S.TrackChangesResolve(OldGen, True), 'Stale token refused');
    RequireMemory(F.Orm.BatchCalls=Calls, 'Neither attempt entered transport');
    RequireMemory(S.TrackChangesResolve(Gen, False), 'Verify again');
    Check(S.TrackChangesAndFlush and (F.Orm.BatchCalls=Calls+1), 'Only authorized replay sent');
    Check((F.SqlCount=5) and (F.SqlCount('Amount=ID')=3) and
      (F.SqlCount('ID=3 AND Amount=31')=1) and
      (F.SqlCount('ID=5 AND LabelText=''new'' AND Amount=50')=1), 'Exact replay SQL');
    Check(S.TrackChangesAndFlush and (F.Orm.BatchCalls=Calls+1), 'Clean follow-up');
    WriteLn('C503_FAULTS completed');
    Flush(Output);
  finally
    F.Free;
  end;
end;
{$endif}
