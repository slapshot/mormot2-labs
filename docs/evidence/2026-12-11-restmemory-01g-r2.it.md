# RESTMEMORY-01G-R2 — Diagnostica batch diretta
[Provenienza, risultati e analisi sorgente](./2026-12-11-restmemory-01g-r2.md).

Controllo ordinario 11/11; batch 12/14, exit 1, zero leak. Checksum archivio verificato. Con opzioni default e boRollbackOnError: HTTP 200, nessuna eccezione, Results[0]=42 ma zero righe SQL. Entrambi i controlli positivi dopo rimozione trigger inseriscono una riga.

Nuova ipotesi causale: MainEngineAdd lascia Result valorizzato con ID esplicito quando InternalExecute fallisce. Il percorso batch a singola operazione tratta ID nonzero come successo. Il codice è ancora presente nell'head upstream ispezionato; non qualificato a runtime.

Correzione candidata minima: azzerare Result nel ramo false di InternalExecute. Separatamente, drenare le cancellazioni anche quando lo storage è vuoto, evitando accessi all'array vuoto. Il retry richiede un contratto distinto e non si risolve con la sola opzione boRollbackOnError.

R3: probe opzionale add-diagnostic, inserimenti ORM diretti con ID automatico/esplicito e duplicato, controllo SQL indipendente. Candidato NON ESEGUITO. Nessuna modifica upstream.
