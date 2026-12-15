program LabScale02PagingRepro;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.base, mormot.core.test, mormot.orm.base,
  mormot.orm.core, mormot.orm.server, mormot.rest.core, mormot.rest.server,
  mormot.rest.sqlite3, mormot.db.raw.sqlite3,
  mormot.db.raw.sqlite3.static, lab.native.runner;

type
  TOrmPagingRow = class(TOrmCaseSensitive)
  private
    FPayload: RawUtf8;
    FRevision: TRecordVersion;
  published
    property Payload: RawUtf8 read FPayload write FPayload;
    property Revision: TRecordVersion read FRevision write FRevision;
  end;

  TPagingTests = class(TSynTestCase)
  private
    procedure Scenario(Limit: Integer; DeletesFirst: Boolean);
  published
    procedure UnboundedControl;
    procedure LimitOne;
    procedure LimitTwo;
    procedure LimitThree;
  end;

  TReproSuite = class(TSynTests)
  published
    procedure Paging;
  end;

procedure TPagingTests.Scenario(Limit: Integer; DeletesFirst: Boolean);
var
  P, R: TRestServerDB;
  Row, CopyRow: TOrmPagingRow;
  IDs: array[0..3] of TID;
  Wanted: array[0..3] of RawUtf8;
  Present: array[0..3] of Boolean;
  I, Pass, Count: Integer;
  V, PV, RV: TRecordVersion;
  FoundP, FoundR: Boolean;
  S: RawUtf8;
begin
  P := nil;
  R := nil;
  Row := nil;
  CopyRow := nil;
  try
    P := TRestServerDB.CreateWithOwnModel(
      [TOrmPagingRow, TOrmTableDeleted], ':memory:', False);
    R := TRestServerDB.CreateWithOwnModel(
      [TOrmPagingRow, TOrmTableDeleted], ':memory:', False);
    P.Server.CreateMissingTables;
    R.Server.CreateMissingTables;
    Row := TOrmPagingRow.Create;
    CopyRow := TOrmPagingRow.Create;
    P.DB.Execute('SELECT sqlite_version()', S);
    WriteLn('SQLITE_VERSION ', S);
    P.DB.Execute('SELECT sqlite_source_id()', S);
    WriteLn('SQLITE_SOURCE_ID ', S);
    WriteLn('SCENARIO limit=', Limit, ' deletes_first=', DeletesFirst);
    for I := Low(IDs) to High(IDs) do
    begin
      Row.IDValue := 0;
      Row.Revision := 0;
      Wanted[I] := 'before-' + RawUtf8(IntToStr(I));
      Row.Payload := Wanted[I];
      IDs[I] := P.Orm.Add(Row, True);
      Check(IDs[I] > 0, 'Primary insert');
      Present[I] := True;
    end;
    Check(R.Orm.TableRowCount(TOrmPagingRow) = 0, 'Independent replica DB');
    V := R.Server.RecordVersionSynchronizeSlave(TOrmPagingRow, P.Orm);
    Check((V > 0) and (V = P.Server.RecordVersionCurrent(TOrmPagingRow)),
      'Initial unbounded pull');
    Check(R.Orm.TableRowCount(TOrmPagingRow) = 4, 'Initial replica count');
    for I := Low(IDs) to High(IDs) do
      if DeletesFirst = (I < 3) then
      begin
        Check(P.Orm.Delete(TOrmPagingRow, IDs[I]), 'Primary delete');
        Present[I] := False;
      end
      else
      begin
        Check(P.Orm.Retrieve(IDs[I], Row), 'Primary row to update');
        Wanted[I] := 'after-' + RawUtf8(IntToStr(I));
        Row.Payload := Wanted[I];
        Check(P.Orm.Update(Row, 'Payload'), 'Primary update');
      end;
    Count := 0;
    for I := Low(IDs) to High(IDs) do
      if Present[I] then
        Inc(Count);
    PV := P.Server.RecordVersionCurrent(TOrmPagingRow);
    Check(P.Orm.TableRowCount(TOrmPagingRow) = Count, 'Primary count');
    for Pass := 1 to 2 do
    begin
      V := R.Server.RecordVersionSynchronizeSlave(TOrmPagingRow, P.Orm, Limit);
      RV := R.Server.RecordVersionCurrent(TOrmPagingRow);
      WriteLn('WATERMARK pass=', Pass, ' primary=', PV,
        ' returned=', V, ' replica=', RV,
        ' primary_count=', Count, ' replica_count=', R.Orm.TableRowCount(TOrmPagingRow));
      Check((V = PV) and (V = RV), 'Watermark agreement');
      for I := Low(IDs) to High(IDs) do
      begin
        FoundP := P.Orm.Retrieve('ID=?', [], [IDs[I]], Row, '*');
        FoundR := R.Orm.Retrieve('ID=?', [], [IDs[I]], CopyRow, '*');
        WriteLn('ROW id=', IDs[I], ' expected_present=', Present[I],
          ' primary_present=', FoundP, ' replica_present=', FoundR);
        Check(FoundP = Present[I], 'Primary presence matches fixture');
        Check(FoundR = Present[I], 'Replica presence matches fixture');
        if Present[I] then
        begin
          Check(FoundP and (Row.Payload = Wanted[I]), 'Primary expected payload');
          Check(FoundR and (CopyRow.Payload = Wanted[I]), 'Replica expected payload');
          Check(FoundP and FoundR and (Row.Revision > 0) and
            (CopyRow.Revision = Row.Revision), 'Row revision agreement');
          if FoundP and FoundR then
            WriteLn('ROW_STATE id=', IDs[I], ' primary=', Row.Payload,
              '/', Row.Revision, ' replica=', CopyRow.Payload, '/', CopyRow.Revision);
        end;
      end;
      Check(R.Orm.TableRowCount(TOrmPagingRow) = Count, 'Replica exact count');
    end;
  finally
    CopyRow.Free;
    Row.Free;
    R.Free;
    P.Free;
  end;
end;

procedure TPagingTests.UnboundedControl;
begin
  Scenario(0, False);
  Scenario(0, True);
end;

procedure TPagingTests.LimitOne;
begin
  Scenario(1, False);
  Scenario(1, True);
end;

procedure TPagingTests.LimitTwo;
begin
  Scenario(2, False);
  Scenario(2, True);
end;

procedure TPagingTests.LimitThree;
begin
  Scenario(3, False);
  Scenario(3, True);
end;

procedure TReproSuite.Paging;
begin
  AddCase(TPagingTests);
end;

begin
  RunNativeSuite(TReproSuite, 'SCALE-02B1-R1 direct ORM paging');
end.
