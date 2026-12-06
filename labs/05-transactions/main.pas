program Lab05Transactions;

{$mode delphi}{$H+}

uses
  cthreads,
  SysUtils,
  mormot.core.test,
  mormot.core.base,
  mormot.orm.core,
  // Include il driver SQLite linkato staticamente, necessario prima di
  // costruire TRestServerDB e provare commit e rollback.
  mormot.db.raw.sqlite3.static,
  mormot.rest.sqlite3;

type
  // Due tabelle volutamente diverse: non basta provare una transazione su una riga.
  TOrmLabAccount = class(TOrm)
  private
    FCode: RawUtf8;
  published
    property Code: RawUtf8 read FCode write FCode;
  end;

  TOrmLabAudit = class(TOrm)
  private
    FMessage: RawUtf8;
  published
    property MessageText: RawUtf8 read FMessage write FMessage;
  end;

type
  TLabCase = class(TSynTestCase)
  private
    procedure CheckAbsent(Server: TRestServerDB; AccountId, AuditId: TID);
    procedure CheckPresent(Server: TRestServerDB; AccountId, AuditId: TID);
  published
    procedure CommitAndRollback;
  end;
  TLabSuite = class(TSynTests)
  published
    procedure Behaviors;
  end;

procedure TLabCase.CheckAbsent(Server: TRestServerDB; AccountId, AuditId: TID);
var
  A: TOrmLabAccount;
  B: TOrmLabAudit;
begin
  // Retrieve non deve trovare alcuna scrittura che sia stata annullata.
  A := TOrmLabAccount.Create;
  try
    Check(not Server.Orm.Retrieve(AccountId, A), 'Rollback left a persisted account');
  finally
    A.Free;
  end;
  B := TOrmLabAudit.Create;
  try
    Check(not Server.Orm.Retrieve(AuditId, B), 'Rollback left a persisted audit event');
  finally
    B.Free;
  end;
end;

procedure TLabCase.CheckPresent(Server: TRestServerDB; AccountId, AuditId: TID);
var
  A: TOrmLabAccount;
  B: TOrmLabAudit;
begin
  A := TOrmLabAccount.Create;
  try
    Check(Server.Orm.Retrieve(AccountId, A), 'Committed account found');
    Check(A.Code = 'test-account', 'Committed account value');
  finally
    A.Free;
  end;
  B := TOrmLabAudit.Create;
  try
    Check(Server.Orm.Retrieve(AuditId, B), 'Committed audit found');
    Check(B.MessageText = 'audit-event', 'Committed audit value');
  finally
    B.Free;
  end;
end;

procedure TLabCase.CommitAndRollback;
var
  Server: TRestServerDB;
  Account: TOrmLabAccount;
  Audit: TOrmLabAudit;
  AccountId, AuditId: TID;
begin
  Server := TRestServerDB.CreateWithOwnModel([TOrmLabAccount, TOrmLabAudit], False);
  try
    Server.Server.CreateMissingTables;
    Account := TOrmLabAccount.Create;
    Audit := nil;
    try
      Audit := TOrmLabAudit.Create;
      Account.Code := 'test-account';
      Audit.MessageText := 'audit-event';

      if not Server.Orm.TransactionBegin(TOrmLabAccount) then
        raise Exception.Create('Unable to begin rollback test');
      try
        AccountId := Server.Orm.Add(Account, True);
        AuditId := Server.Orm.Add(Audit, True);
        Check((AccountId > 0) and (AuditId > 0), 'Both rollback inserts');
        if (AccountId <= 0) or (AuditId <= 0) then Exit;
      finally
        // Il rollback è intenzionale anche in assenza di eccezioni.
        Server.Orm.RollBack;
      end;
      CheckAbsent(Server, AccountId, AuditId);

      if not Server.Orm.TransactionBegin(TOrmLabAccount) then
        raise Exception.Create('Unable to begin commit test');
      try
        AccountId := Server.Orm.Add(Account, True);
        AuditId := Server.Orm.Add(Audit, True);
        Check((AccountId > 0) and (AuditId > 0), 'Both commit inserts');
        if (AccountId <= 0) or (AuditId <= 0) then
          raise Exception.Create('Insert failed; rollback required');
        Server.Orm.Commit;
      except
        // Nessuna transazione deve rimanere aperta se la commit fallisce.
        Server.Orm.RollBack;
        raise;
      end;
      CheckPresent(Server, AccountId, AuditId);

    finally
      Audit.Free;
      Account.Free;
    end;
  finally
    Server.Free;
  end;
end;

procedure TLabSuite.Behaviors;
begin
  AddCase(TLabCase);
end;

begin
  TLabSuite.RunAsConsole('Lab 05 - native regression');
end.
