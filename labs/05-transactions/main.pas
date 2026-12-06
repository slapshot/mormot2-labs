program Lab05Transactions;

{$mode delphi}{$H+}

uses
  SysUtils,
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

procedure CheckAbsent(Server: TRestServerDB; AccountId, AuditId: TID);
var
  A: TOrmLabAccount;
  B: TOrmLabAudit;
begin
  // Retrieve non deve trovare alcuna scrittura che sia stata annullata.
  A := TOrmLabAccount.Create;
  try
    if Server.Orm.Retrieve(AccountId, A) then
      raise Exception.Create('Rollback left a persisted account');
  finally
    A.Free;
  end;
  B := TOrmLabAudit.Create;
  try
    if Server.Orm.Retrieve(AuditId, B) then
      raise Exception.Create('Rollback left a persisted audit event');
  finally
    B.Free;
  end;
end;

procedure CheckPresent(Server: TRestServerDB; AccountId, AuditId: TID);
var
  A: TOrmLabAccount;
  B: TOrmLabAudit;
begin
  A := TOrmLabAccount.Create;
  try
    if (not Server.Orm.Retrieve(AccountId, A)) or (A.Code <> 'test-account') then
      raise Exception.Create('Committed account not found');
  finally
    A.Free;
  end;
  B := TOrmLabAudit.Create;
  try
    if (not Server.Orm.Retrieve(AuditId, B)) or
       (B.MessageText <> 'audit-event') then
      raise Exception.Create('Committed audit not found');
  finally
    B.Free;
  end;
end;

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
    Audit := TOrmLabAudit.Create;
    try
      Account.Code := 'test-account';
      Audit.MessageText := 'audit-event';

      if not Server.Orm.TransactionBegin(TOrmLabAccount) then
        raise Exception.Create('Unable to begin rollback test');
      try
        AccountId := Server.Orm.Add(Account, True);
        AuditId := Server.Orm.Add(Audit, True);
        if (AccountId <= 0) or (AuditId <= 0) then
          raise Exception.Create('Insert failed during rollback test');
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
        if (AccountId <= 0) or (AuditId <= 0) then
          raise Exception.Create('Insert failed during commit test');
        Server.Orm.Commit;
      except
        // Nessuna transazione deve rimanere aperta se la commit fallisce.
        Server.Orm.RollBack;
        raise;
      end;
      CheckPresent(Server, AccountId, AuditId);
      WriteLn('PASS Lab 05: SQLite multi-table rollback and commit');
    finally
      Audit.Free;
      Account.Free;
    end;
  finally
    Server.Free;
  end;
end.
