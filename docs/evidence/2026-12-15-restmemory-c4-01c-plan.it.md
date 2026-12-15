# RESTMEMORY-C4-01C — Runner regressione headless ufficiale

**Stato: PASS — confronto headless official/C3/C4 completo e review sorgente/lifecycle superata.** C4-01B ha superato il gate nativo circoscritto. C4-01 è ora completato; questo documento registra il confronto headless finale e la review sorgente/lifecycle prima della pianificazione C4-02.

## Motivazione

Il progetto di regressione ufficiale mORMot2 è `test/mormot2tests.dpr`. La suite ORM include `TTestSqliteMemory.StorageTrackChanges` in `test/test.orm.sqlite3.pas`, oltre ai test ORM, SQLite, client/server e multithread. Il diff framework official→C4 è stato verificato e contiene soltanto `src/orm/mormot.orm.storage.pas`; progetto test e unità ORM/thread interessate sono identici tra official, C3 e C4.

## Revisioni

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`

## Protocollo

[Runner](../../scripts/qualify-restmemory-c4-01c.sh), SHA-256 `b351ca69066f9478a7121880c270d245b5ed2a4b502e03f3d3e658e020c33377`.

- Tre worktree detached isolati, tre build indipendenti e tre esecuzioni headless complete in sequenza. Nessuna modifica ai sorgenti.
- FPC 3.2.5, x86-64 O3 e configurazione mORMot x64mm, come il precedente profilo FULL-R1C.
- `NOSQLITE3STATIC` è intenzionale: il progetto upstream seleziona altrimenti SQLite statica bundled 3.51.2. Questo gate deve usare SQLite dinamica 3.54.1 alt1 e il relativo source ID, come le precedenti prove comparative.
- Verificati launcher/compiler FPC, libreria SQLite, OpenSSL 4.1.1 e i tre oggetti statici di supporto.
- Ogni eseguibile viene compilato ed eseguito sotto un percorso corto `/tmp`, per evitare il precedente problema di lunghezza dei socket Unix. Anche le directory temporanee runtime sono corte.
- Comando: `mormot2tests --nontp --fullthreads`. Nessuna credenziale Oracle o di database esterni; UI esclusa dalla build.
- Il parser richiede 21 riepiloghi di gruppo per variante, nomi dei gruppi identici, zero fallimenti per ogni gruppo, quadratura tra somme dei gruppi e totale, terminatore finale PASS ed exit code zero. I totali di asserzioni possono variare nei test sensibili a tempo/concorrenza; non è richiesta uguaglianza dei conteggi.
- Il runner usa `core.whitespace=cr-at-eol` per il sorgente Pascal upstream in CRLF, mantenendo gli altri controlli whitespace senza riscrivere i file. Include esplicitamente e verifica le directory delle unità ECC/JOP referenziate dal DPR ufficiale. L'output di compilazione e test viene mostrato in tempo reale nel terminale foreground tramite `tee`, mentre gli stessi log vengono conservati nell'archivio locale delle evidenze. Log grezzi, metadati host e archivi restano locali in `build/evidence`, secondo le regole del repository. Si pubblicano soltanto risultati aggregati e checksum legati alle revisioni.

## Review statica sorgente/lifecycle — PASS (15 dicembre, sola analisi sorgente)

Il diff official→C4 è limitato all'unità storage; C4 estrae tre operazioni coese senza cambiare l'algoritmo C3:
- L'ammissione del flush resta in `TrackChangesAndFlush`: sotto StorageLock rifiuta flush sovrapposti, blocca snapshot irrisolti salvo replay autorizzato esplicitamente, acquisisce l'offset di tracking e marca il flush come running prima di rilasciare il lock.
- `CaptureTrackedChanges` mantiene discovery e capture nello stesso intervallo StorageLock. Pubblica payload posseduto e risultati attesi prima di azzerare ID di delete/dirty mask. Se il capture fallisce, lo stato dirty sorgente resta intatto. Discovery non viene separata in un secondo pass/helper: condivide lock e invarianti di traversata con la cattura.
- `SendTrackedChanges` copia lo snapshot conservato in un buffer wire modificabile, invia fuori da StorageLock e valida status HTTP, cardinalità e ogni risultato atteso.
- `CompleteTrackedChanges` riacquisisce StorageLock, cancella lo snapshot soltanto in caso di successo e rilascia sempre il flag running. Il finally annidato esterno la invoca anche se la distruzione del batch solleva un'eccezione.
- `TrackChangesUnresolved`, `TrackChangesResolve` e la configurazione `TrackChanges` rifiutano o nascondono lo stato in-flight. Le mutazioni durante l'invio senza lock possono impostare nuove dirty mask senza alterare lo snapshot in-flight.

È review statica più i probe runtime C4-01B, non una prova della distruzione concorrente dello storage; tale scenario lifecycle resta non supportato/fuori ambito. La decomposizione è ritenuta sufficiente per C4-01; altri wrapper non introdurrebbero invarianti distinte.

## Nuova esecuzione superata — 15 dicembre 2026

Il runner corretto ha completato tutte e tre le build e le suite headless complete. Official: 21 gruppi, 211.886.358 asserzioni, zero fallimenti, exit 0 (54,49 s). C3: 21 gruppi, 211.712.414 asserzioni, zero fallimenti, exit 0 (53,15 s). C4: 21 gruppi, 211.634.604 asserzioni, zero fallimenti, exit 0 (54,75 s). I nomi dei 21 gruppi coincidono tra le varianti e ogni totale di gruppo/complessivo torna. Vedere [evidenza C4-01C](2026-12-15-restmemory-c4-01c.it.md).

Tutte e tre le build sono state collegate correttamente. L'unica diagnostica è il medesimo warning non fatale sul metodo ereditato `TerminatedSet` in `mormot.core.threads.pas(738,15)`. Nessuna libreria condivisa irrisolta. L'archivio confronto completo e quello separato di preflight hanno superato i rispettivi checksum SHA-256 forniti.

La review sorgente/lifecycle è PASS: il diff C4 resta isolato all'unità storage e conserva le invarianti documentate di capture/send/completion. La distruzione concorrente resta fuori ambito.

## Prima esecuzione — bloccata durante la build

I primi due tentativi completi hanno superato preflight e integrità dei sorgenti, ma la compilazione ufficiale si è fermata perché il percorso di ricerca unità FPC ometteva `src/tools/ecc` e `src/tools/jop`, entrambe referenziate esplicitamente da `test/mormot2tests.dpr`. Nessuna suite è stata eseguita. Il runner corretto aggiunge e verifica entrambe le directory e registra i relativi hash. Per gli SHA-256 esatti degli archivi e la registrazione del blocco, vedere `PROGRESS.it.md`.

## Limiti

È una regressione headless della suite disponibile, non un benchmark né una certificazione universale dei backend. Oracle non viene esercitato senza credenziali; DuckDB server può non produrre asserzioni; UI esclusa. Non prova la distruzione concorrente di uno storage ancora vivo. Review statica sorgente/lifecycle PASS come sopra. La regressione headless ufficiale resta l'ultimo gate esecutivo C4-01C; la distruzione concorrente resta fuori ambito.

FULL-R1C storico (14 dicembre) aveva già riportato zero fallimenti su official e C3; questo gate ricompila e riesegue tutte e tre le revisioni nella stessa sessione controllata, includendo C4. Nessun merge, push upstream, integrazione prodotto o ottimizzazione algoritmica autorizzati da questo runner.
