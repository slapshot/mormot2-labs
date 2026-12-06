unit lab.bom.repository;
{$mode delphi}{$H+}
interface
uses lab.bom.domain;
type
  TCommitOutcome=(coCommitted,coConflict,coRolledBack);
  // Contratto mirato all'aggregato, non duplicazione CRUD di IRestOrm.
  // Commit atomico: ogni Revision attesa deve coincidere, oppure nessuna
  // modifica e' persistita. Le eccezioni non garantiscono esito noto.
  IMonitorStore=interface
    ['{E0C74863-DA4C-4B33-95AC-0885F322DDF4}']
    function Load(ID:Int64):TMonitorSnapshot;
    function Commit(const Changes:TMonitorChanges):TCommitOutcome;
  end;
implementation
end.
