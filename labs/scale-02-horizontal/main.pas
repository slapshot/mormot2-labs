program LabScale02Horizontal;

{$mode delphi}{$H+}

uses
  {$I mormot.uses.inc}
  SysUtils, mormot.core.base, mormot.core.test, mormot.orm.base,
  mormot.db.raw.sqlite3.static, lab.native.runner, lab.scale.replication;

type
  TReplicationTests = class(TSynTestCase)
  private
    procedure CompareRow(Primary, Replica: TReplicationNode; ID: TID;
      const Expected: RawUtf8);
    procedure Converge(Primary, Replica: TReplicationNode);
  published
    procedure IncrementalCrud;
    procedure RawSqlBoundary;
    procedure RoleContracts;
  end;

  TLabSuite = class(TSynTests)
  published
    procedure Replication;
  end;

procedure TReplicationTests.CompareRow(Primary, Replica: TReplicationNode;
  ID: TID; const Expected: RawUtf8);
var
  P, R: RawUtf8;
  PV, RV: TRecordVersion;
begin
  Check(Primary.Read(ID, P, PV), 'Primary row exists');
  Check(Replica.Read(ID, R, RV), 'Replica row exists');
  Check(P = Expected, 'Primary expected payload');
  Check(R = Expected, 'Replica expected payload');
  Check((PV > 0) and (PV = RV), 'Identical positive row revision');
end;

procedure TReplicationTests.Converge(Primary, Replica: TReplicationNode);
var
  V: TRecordVersion;
begin
  V := Replica.SynchronizeFrom(Primary);
  Check(V = Primary.Current, 'Returned revision reaches primary');
  Check(V = Replica.Current, 'Replica current revision agrees');
  Check(Replica.SynchronizeFrom(Primary) = V, 'No-op replay is stable');
end;

procedure TReplicationTests.IncrementalCrud;
var
  P, R: TReplicationNode;
  A, B, C: TID;
  V: TRecordVersion;
  Text: RawUtf8;
begin
  P := TReplicationNode.Create(rrPrimary);
  R := nil;
  try
    R := TReplicationNode.Create(rrReplica);
    P.ReportSQLite;
    Check(P.Current = 0, 'Empty primary revision');
    Check((P.RowCount = 0) and (R.RowCount = 0), 'Both DBs empty');
    Converge(P, R);
    A := P.Add('alpha');
    B := P.Add('beta');
    Check(not R.Read(A, Text, V), 'Replica is not implicitly current');
    Converge(P, R);
    CompareRow(P, R, A, 'alpha');
    CompareRow(P, R, B, 'beta');
    Check((P.RowCount = 2) and (R.RowCount = 2), 'Exact initial cardinality');
    V := P.Current;
    P.Update(A, 'alpha-2');
    P.Update(A, 'alpha-3');
    C := P.Add('gamma');
    P.Delete(B);
    Check(P.Current > V, 'Monotonic revision');
    Check(R.Read(A, Text, V) and (Text = 'alpha'), 'Expected stale value');
    Converge(P, R);
    CompareRow(P, R, A, 'alpha-3');
    CompareRow(P, R, C, 'gamma');
    Check(not P.Read(B, Text, V), 'Primary deletion');
    Check(not R.Read(B, Text, V), 'Replica deletion');
    Check((P.RowCount = 2) and (R.RowCount = 2), 'Exact mixed cardinality');
    P.Delete(A);
    P.Delete(C);
    Converge(P, R);
    Check(not R.Read(A, Text, V), 'Last rows removed');
    Check(not R.Read(C, Text, V), 'Empty replica');
    Check(R.Current > 0, 'Deletion revision retained');
    Check((P.RowCount = 0) and (R.RowCount = 0), 'No unexpected rows');
  finally
    R.Free;
    P.Free;
  end;
end;

procedure TReplicationTests.RawSqlBoundary;
var
  P, R: TReplicationNode;
  ID: TID;
  V, Before, RowVersion: TRecordVersion;
  Text: RawUtf8;
begin
  P := TReplicationNode.Create(rrPrimary);
  R := nil;
  try
    R := TReplicationNode.Create(rrReplica);
    ID := P.Add('tracked');
    Converge(P, R);
    Before := P.Current;
    P.FixtureRawUpdate;
    Check(P.Read(ID, Text, RowVersion) and (Text = 'raw-bypass'),
      'Negative control actually changed primary payload');
    Check(RowVersion = Before, 'Raw SQL did not advance row version');
    V := R.SynchronizeFrom(P);
    Check(V = Before, 'Version-based pull did not detect raw update');
    Check(R.Read(ID, Text, RowVersion) and (Text = 'tracked'),
      'Unversioned change is not replicated');
  finally
    R.Free;
    P.Free;
  end;
end;

procedure TReplicationTests.RoleContracts;
var
  P, R: TReplicationNode;
  Rejected: Boolean;
begin
  P := TReplicationNode.Create(rrPrimary);
  R := nil;
  try
    R := TReplicationNode.Create(rrReplica);
    Rejected := False;
    try
      R.Add('forbidden');
    except
      on E: EInvalidOp do Rejected := True;
    end;
    Check(Rejected, 'Replica mutation rejected');
    Rejected := False;
    try
      P.SynchronizeFrom(R);
    except
      on E: EInvalidOp do Rejected := True;
    end;
    Check(Rejected, 'Primary cannot pull from replica');
    Rejected := False;
    try
      R.SynchronizeFrom(R);
    except
      on E: EInvalidOp do Rejected := True;
    end;
    Check(Rejected, 'Self replication rejected');
    Check((P.Current = 0) and (R.Current = 0), 'No writes from rejected calls');
  finally
    R.Free;
    P.Free;
  end;
end;

procedure TLabSuite.Replication;
begin
  AddCase(TReplicationTests);
end;

begin
  RunNativeSuite(TLabSuite, 'SCALE-02A - native ORM replication');
end.
