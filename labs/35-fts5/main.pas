program Lab35Fts5;
{$mode delphi}{$H+}
uses
  cthreads, SysUtils, mormot.core.test, lab.native.runner, mormot.core.base, mormot.core.os, mormot.core.perf,
  mormot.db.raw.sqlite3, mormot.db.raw.sqlite3.static;

procedure Require(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg) end;

function Body(Id: Integer): RawUtf8;
begin
  if Id mod 10 = 0 then Result := 'alpha beta cafe'
  else if Id mod 10 = 1 then Result := 'alpha gamma'
  else Result := 'omega delta';
end;

procedure Seed(DB: TSqlDataBase; N: Integer; Fts: Boolean);
var R: TSqlRequest; I: Integer; Sql: RawUtf8;
begin
  if Fts then
  begin
    // Gate esplicito: la SQLite statica pinned deve supportare FTS5.
    // Nessun fallback silenzioso a FTS4 o libsqlite di sistema.
    DB.Execute('CREATE VIRTUAL TABLE docs USING fts5(body, tokenize="unicode61")');
    Sql := 'INSERT INTO docs(rowid,body) VALUES(?,?)';
  end
  else
  begin
    DB.Execute('CREATE TABLE docs(id INTEGER PRIMARY KEY, body TEXT NOT NULL)');
    Sql := 'INSERT INTO docs(id,body) VALUES(?,?)';
  end;
  DB.Execute('BEGIN IMMEDIATE');
  try
    R.Prepare(DB.DB, Sql);
    try
      for I := 1 to N do
      begin
        R.Bind(1, Int64(I));
        R.Bind(2, Body(I));
        Require(R.Step = SQLITE_DONE, 'Insert step');
        Require(R.Reset = SQLITE_OK, 'Insert reset');
      end;
    finally R.Close end;
    DB.Execute('COMMIT');
  except DB.Execute('ROLLBACK'); raise end;
end;

procedure Query(DB: TSqlDataBase; const Sql, Term: RawUtf8;
  Reps: Integer; out Count, Sum: Int64);
var R: TSqlRequest; I: Integer; Code: Integer;
begin
  Count := 0; Sum := 0;
  R.Prepare(DB.DB, Sql);
  try
    for I := 1 to Reps do
    begin
      R.Bind(1, Term);
      Code := R.Step;
      while Code = SQLITE_ROW do
      begin
        Inc(Count); Inc(Sum, R.FieldInt(0));
        Code := R.Step;
      end;
      Require(Code = SQLITE_DONE, 'Query step');
      Require(R.Reset = SQLITE_OK, 'Query reset');
    end;
  finally R.Close end;
end;

procedure Run(const Mode: string; N, Reps: Integer);
var DB: TSqlDataBase; T: TPrecisionTimer; BuildUs, QueryUs, C, S: Int64;
    Sql, Term: RawUtf8;
begin
  Require((Mode = 'match') or (Mode = 'like') or
    (Mode = 'prefix') or (Mode = 'phrase') or (Mode = 'mutation'), 'Mode');
  DB := TSqlDataBase.Create('fixture.db');
  try
    T.Start;
    Seed(DB, N, Mode <> 'like');
    BuildUs := T.StopInMicroSec;
    Sql := 'SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid';
    Term := 'alpha';
    if Mode = 'like' then
    begin
      Sql := 'SELECT id FROM docs WHERE body LIKE ? ORDER BY id';
      Term := '%alpha%';
    end
    else if Mode = 'prefix' then Term := 'alp*'
    else if Mode = 'phrase' then Term := '"alpha beta"'
    else if Mode = 'mutation' then
    begin
      // ID 1 contiene alpha; update, delete e nuovo insert sono atomici.
      DB.Execute('BEGIN IMMEDIATE');
      try
        DB.Execute('UPDATE docs SET body=''omega delta'' WHERE rowid=1');
        DB.Execute('DELETE FROM docs WHERE rowid=10');
        DB.Execute('INSERT INTO docs(rowid,body) VALUES(' +
          RawUtf8(IntToStr(N+1)) + ',''alpha beta'')');
        DB.Execute('COMMIT');
      except DB.Execute('ROLLBACK'); raise end;
    end;
    T.Start;
    Query(DB, Sql, Term, Reps, C, S);
    QueryUs := T.StopInMicroSec;
    WriteLn('BUILD_US ', BuildUs);
    WriteLn('QUERY_US ', QueryUs);
    WriteLn('COUNT ', C); WriteLn('SUM ', S);
  finally DB.Free end;
end;

type
  TFtsTests=class(TSynTestCase)
  published
    procedure Search;
  end;
  TLabSuite=class(TSynTests)
  published
    procedure Fts;
  end;
procedure TFtsTests.Search;
var DB:TSqlDataBase; C,S:Int64;
begin
  DB:=TSqlDataBase.Create(':memory:');
  try
    Seed(DB,100,True);
    Query(DB,'SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid','alpha',1,C,S);
    Check(C=20,'Alpha count'); Check(S=1010,'Alpha rowid sum');
    Query(DB,'SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid','"alpha beta"',1,C,S);
    Check(C=10,'Phrase count'); Check(S=550,'Phrase sum');
    DB.Execute('UPDATE docs SET body=''omega delta'' WHERE rowid=1');
    DB.Execute('DELETE FROM docs WHERE rowid=10');
    DB.Execute('INSERT INTO docs(rowid,body) VALUES(101,''alpha beta'')');
    Query(DB,'SELECT rowid FROM docs WHERE docs MATCH ? ORDER BY rowid','alp*',1,C,S);
    Check(C=19,'Mutation count'); Check(S=1100,'Mutation sum');
  finally DB.Free end;
end;
procedure TLabSuite.Fts;
begin AddCase(TFtsTests) end;

var N, Reps: Integer;
begin
  if ParamCount=0 then begin RunNativeSuite(TLabSuite,'Lab 35 - FTS5'); Exit end;
  ExitCode := 2;
  if (ParamCount = 3) and TryStrToInt(ParamStr(2), N) and
     TryStrToInt(ParamStr(3), Reps) and (N >= 10) and (N <= 100000) and
     (Reps >= 1) and (Reps <= 100) then
  try
    Run(ParamStr(1), N, Reps);
    WriteLn('PASS Lab 35'); ExitCode := 0;
  except on E: Exception do
    begin WriteLn(StdErr, 'FAIL ', E.ClassName, ': ', E.Message); ExitCode := 1 end;
  end;
end.
