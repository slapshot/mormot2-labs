# RESTMEMORY — Famiglia Lab 53
[English](RESTMEMORY.md)

Stato: l'audit dei sorgenti e i programmi sperimentali Lab 53 restano separati dal prodotto. Il candidato tracking/flush C4-02B ha superato la qualificazione native e prestazionale paired al pin; restano aperti i gate più ampi di durabilità, crash recovery, concorrenza e integrazione. Numerazione 53 per rispettare le riserve 45–52 della roadmap. Pin di audit: `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; nessun cambio delle dipendenze globali.

## Audit
Il server FullMemory crea uno storage per classe ORM; supporta CRUD e SQL limitato. Lo storage usa hash ID e hash per campi univoci, scansioni per gli altri campi; l'accesso diretto richiede lock, le copie sono del chiamante. Il sorgente upstream indica circa 100.000 righe come limite d'impiego previsto ed esclude il commit ACID su disco. Il test ufficiale copre CRUD, batch, query semplici e riapertura; non qualifica write-behind durevole. Consultare i link puntuali nella [versione inglese](RESTMEMORY.md).

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3): possibile cancellazione finale non propagata, dirty bit azzerati prima del risultato di BatchSend. UpdateFile sostituisce il file precedente senza dimostrare atomicità. Sono ipotesi da riprodurre, non bug confermati.

Riutilizzare i Lab 03, 23C2, 24B, 25 e 38; non duplicare code, identity map o unit of work. Il BOM sperimentale usa TMemoryFixture, TRestServerFullMemory, TRestOrmServerFullMemory, TRestStorageInMemory e TOrmLabMemoryItem; TTrackingFixture possiede anche TRestServerDB. Lo storage costruisce TRestBatch e invia tramite IRestOrm. Il dominio applicativo resta indipendente. Diagramma e matrice completa nella [versione inglese](RESTMEMORY.md).

## Gate
- 00: audit parziale.
- 01A/53A, 01B/53B, 01D/53D: sorgenti candidati. 01E/53E: candidato C4-02B tracking/flush qualificato; probe più ampi issue/retry e lifecycle restano separati.
- 01C/53C: baseline sequenziale candidata (resta confronto multi-backend); 01F: concorrenza; 01G: primo riproduttore candidato per rifiuto INSERT/retry in 53E, altri guasti pianificati; 01H: baseline SQLite.
- 02A–D: group commit, backpressure, journal/replay, ibrido, subordinati alle evidenze.
- 03A–E: lifecycle, segnali/crash, boot ID, snapshot atomici, soak.
- 04: integrazione condizionata alla definizione dei contratti.

ACK post-commit non equivale ad ammissione in RAM. Misurare acquisizione, persistenza e dati recuperabili separatamente; throughput, p50/p95/p99, lock, RSS/PSS, I/O wait, recovery. SIGKILL non equivale a power loss. Non modificare la persistenza del prodotto.

## C4-02B — ottimizzazione tracking/flush qualificata

[Risultati ed evidenze C4-02B](evidence/2026-12-15-restmemory-c4-02b-results.it.md): 1.708/1.708 asserzioni native, 26 report HeapTrc puliti, 150 processi benchmark e 24 coppie abbinate per cardinalità. A 100k righe, single-middle, single-last e sparse-tail migliorano rispettivamente del 38,571%, 53,392% e 40,279%, ciascuno in 24/24 coppie. Il candidato modifica soltanto due posizioni iniziali dei cicli in `CaptureTrackedChanges`; non dimostra durabilità su disco o garanzie di crash recovery. Il branch framework resta isolato in attesa di una decisione d'integrazione separata.

## Qualifica iniziale
```bash
export LAB_MORMOT_SHA=18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff
export LAB_SQLITE_MODE=dynamic
bash scripts/test-native.sh 53a-restmemory-crud 53b-restmemory-storage 53c-restmemory-benchmark 53d-restmemory-snapshot 53e-restmemory-tracking
```
Impostare MORMOT_DIR, FPC_BIN e LD_LIBRARY_PATH sui percorsi locali effettivi. La riproduzione rigorosa separata è descritta nel README 53E. Registrare revisioni, versione e source ID SQLite, parametri, exit status, heap trace e SHA256; mantenere i log grezzi privati. Nessun PASS prima della compilazione ed esecuzione. Il capitolo tecnico/editoriale separerà teoria, audit ed evidenze misurate.

## Evidenze 11 dicembre 2026

[RESTMEMORY-01G-R1](evidence/2026-12-11-restmemory-01g-r1.it.md): entrambe le anomalie riprodotte al pin. Il nuovo probe opzionale `batch-diagnostic` confronta default e boRollbackOnError, candidato NON ESEGUITO.

## R2 / R3 — Inserimento con ID esplicito

[RESTMEMORY-01G-R2](evidence/2026-12-11-restmemory-01g-r2.it.md): il batch a singola operazione restituisce ID positivo nonostante il rifiuto SQL, anche con boRollbackOnError. Probe opzionale `add-diagnostic` per isolare Add diretto e ID duplicato; NON ESEGUITO.

## R3 — Add ORM diretto

[RESTMEMORY-01G-R3](evidence/2026-12-11-restmemory-01g-r3.it.md): riprodotto falso successo con ID esplicito e ID duplicato senza batch; patch ancora da qualificare.

## R4 — Qualificazione A/B locale della Patch A

Eseguire `bash scripts/qualify-restmemory-patch-a.sh` dalla checkout dei Labs aggiornata. Gate sperimentale esplicito, non suite ordinaria. Due worktree del framework e uno dei Labs, isolati nella directory worktrees. Baseline fissa d3eb95d0cfcc80f25f6093781800564858f46117; unica modifica candidata: restituire zero da MainEngineAdd quando InternalExecute fallisce. Commit esclusivamente locale, nessun push. FPC 3.2.5 e SQLite 3.54.1 alt1 identici a R3. Matrice attesa: controllo ordinario 11/11 entrambi; Add e Batch diretti 12/14 originali, 14/14 patch; ultima cancellazione 3/6 e retry 1/4 entrambi. Ogni fallimento atteso è distinto da esiti inattesi mediante exit code, asserzioni native, source ID e HeapTrc. Evidenze e worktree conservati. Qualificazione runtime e regressione più ampia ancora necessarie prima di proporre la patch. Nessun test dichiarato eseguito.

## R4 — Risultati verificati

[RESTMEMORY-01G-R4](evidence/2026-12-11-restmemory-01g-r4.it.md): gate A/B completato exit 0, 98 asserzioni, dieci esiti attesi e zero leak; Patch A qualificata per Add e batch singolo. Regressione estesa, cancellazione e retry ancora aperti.

## R4B — Regressione estesa verificata

[RESTMEMORY-01G-R4B](evidence/2026-12-11-restmemory-01g-r4b.it.md): 30/30 suite e 998/998 asserzioni, zero leak. Compilazione parallela a 8 worker disponibile, accelerazione da misurare.

Controprova R4B a otto worker verificata: 30/30 suite, 998/998 asserzioni, wall time compilazione 49 s; vedere le evidenze per i limiti del confronto temporale.

## R5 — Candidato Patch B indipendente (NON ESEGUITO)

`bash scripts/qualify-restmemory-patch-b.sh` crea worktree separati per framework e Labs con la baseline R4 d3eb95d0 e un candidato locale che modifica soltanto mormot.orm.storage.pas. Patch A volutamente assente. Il ritorno anticipato richiede sia memoria vuota sia assenza di cancellazioni pendenti; la scansione vuota non indicizza un array vuoto; in caso di errore BatchSend il logger di classe è fallback se l'interfaccia è nil (difesa non qualificata dai probe di cancellazione riuscita). Invariati retention dello stato dirty, risultati per riga e retry. Due build integrali indipendenti in parallelo; prove native sequenziali. Hash SQLite identico a R4 e source ID verificato in ogni probe. Nuovo probe `empty-deletion`: memoria inizialmente vuota, cancellazione singola e multipla, flush ripetuto e ripopolamento (17 asserzioni previste). Matrice attesa originale -> Patch B: ordinario 11/11 invariato; issue3 3/6 -> 6/6; empty-deletion 13/17 -> 17/17; Add e Batch diretti 12/14 invariati; retry 1/4 invariato. Previsioni da qualificare a runtime. Nessun invio upstream.

## R5 — Evidenza runtime iniziale

[RESTMEMORY-01G-R5](evidence/2026-12-12-restmemory-01g-r5.it.md): matrice nativa interamente confermata, 132 asserzioni, zero leak. Gate exit 1 per interleaving del log source ID; correzione buffering candidata, rilancio necessario.

R5 PASS formale verificato; vedere le evidenze collegate. Eseguire `bash scripts/qualify-restmemory-patch-b-regression.sh /percorso/worktree-restmemory-r5-completato` per la regressione mirata di 15 suite per variante (otto worker predefiniti). Da eseguire.

## R5B — Regressione estesa verificata; candidato R5C

[RESTMEMORY-01G-R5B](evidence/2026-12-12-restmemory-01g-r5b.it.md): 30/30 suite, 998 asserzioni, zero leak, 50 s build parallele. R5C: `bash scripts/qualify-restmemory-patch-b-logger.sh /percorso/worktree-restmemory-r5-qualificati` (nuovo probe mirato di errore; NON ESEGUITO).

## R5C — Fault injection verificata

[RESTMEMORY-01G-R5C](evidence/2026-12-12-restmemory-01g-r5c.it.md): exit 0, 34 asserzioni, quattro esiti attesi, zero leak. Patch B restituisce False senza eccezioni su errore batch iniettato prima di SQL; retry ancora aperto.

## R6A — Contratto retry, candidato

[RESTMEMORY-01G-R6A](evidence/2026-12-12-restmemory-01g-r6a.it.md): NON ESEGUITO; `bash scripts/characterize-restmemory-patch-c.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6A verified; R6B candidate

R6A verificato: 29 asserzioni, tre fallimenti attesi, zero leak. R6B non eseguito. [R6B](evidence/2026-12-12-restmemory-01g-r6b.it.md): `bash scripts/characterize-restmemory-patch-c-transactions.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6B verified; R6C candidate

R6B verificato: 32/32, zero leak. R6C NON ESEGUITO. [R6C](evidence/2026-12-12-restmemory-01g-r6c.it.md): `bash scripts/characterize-restmemory-patch-c-tracking.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6C verified; R7A candidate

R6C verificato: 62 asserzioni, sei fallimenti attesi, zero leak. R7A NON ESEGUITO. [R7A](evidence/2026-12-12-restmemory-01g-r7a.it.md): `bash scripts/qualify-restmemory-patch-c1.sh /path/to/qualified/restmemory-r5-worktrees`.

## R7A verified; R7B candidate

R7A verificato: 253 asserzioni, 17 esiti conformi, zero leak. R7B NON ESEGUITO. [R7B](evidence/2026-12-12-restmemory-01g-r7b.it.md): `bash scripts/qualify-restmemory-patch-c1-concurrency.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7B verified; R7C candidate

R7B verificato: 123/123 asserzioni, quattro esecuzioni, zero leak. R7C NON ESEGUITO. [R7C](evidence/2026-12-12-restmemory-01g-r7c.it.md): `bash scripts/qualify-restmemory-patch-c1-capture.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7C verified; R7D candidate

R7C verificato: 157/157 asserzioni, cinque esecuzioni, zero leak. R7D NON ESEGUITO. [R7D](evidence/2026-12-12-restmemory-01g-r7d.it.md): `bash scripts/benchmark-restmemory-patch-c1.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D first attempt failed; R7D1 diagnostic candidate

R7D exit 1 sul primo warmup AB; candidato non eseguito. R7D1 NON ESEGUITO. [R7D1](evidence/2026-12-12-restmemory-01g-r7d1.it.md): `bash scripts/diagnose-restmemory-patch-c1-bench.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D1 diagnostic result; R7D2 candidate

R7D1: debug 6/6, release 0/6; maschere u00/u01/u03 errate nel batch prima del parsing. R7D2 NON ESEGUITO. [R7D2](evidence/2026-12-12-restmemory-01g-r7d2.it.md): `bash scripts/diagnose-restmemory-field-masks.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D2 diagnostic result; R7D3 candidate

R7D2: 290/336, tutte le prove di tracking residente falliscono. R7D3 NON ESEGUITO. [R7D3](evidence/2026-12-12-restmemory-01g-r7d3.it.md): `bash scripts/diagnose-restmemory-mask-union.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D3 diagnostic result; R7D4 candidate

R7D3: 507/576, D1/D2 respinte, tracking diretto 72/72. Individuata variabile non inizializzata in EngineUpdate. R7D4 NON ESEGUITO. [R7D4](evidence/2026-12-12-restmemory-01g-r7d4.it.md): `bash scripts/qualify-restmemory-engine-mask.sh /path/to/qualified/restmemory-c1-worktrees`.

Ulteriore riproduzione R7D1 (archivio ore 13:00) verificata su Labs 0ce450ad: stesso difetto AB/ABC1, sei debug PASS e sei release FAIL. Vedere evidenza R7D1; R7D4 ancora da qualificare.

## R7D4 verificato; candidati R7D5 e R7D6

R7D4 PASS, candidati 744/744 e 24/24 esecuzioni; baseline riprodotta, niente HeapTrc in questo gate. [R7D5](evidence/2026-12-12-restmemory-01g-r7d5.it.md): `bash scripts/qualify-restmemory-engine-mask-isolated.sh /path/to/engine-mask-candidates-directory`. Dopo R7D5, [R7D6](evidence/2026-12-12-restmemory-01g-r7d6.it.md): `bash scripts/benchmark-restmemory-patch-c1-d.sh /path/to/engine-mask-candidates-directory`. Entrambi NON ESEGUITI.

R7D5 primo tentativo: exit 1 per due suite upstream interrotte dopo maschere errate; candidati 496/496 e 17/17 esecuzioni, 17 heap trace zero leak. Runner R1 distingue le sole due firme osservate; rerun NON ESEGUITO. Nessuna modifica framework.

## R7D5 R1 e R7D6 verificati

[R7D5](evidence/2026-12-12-restmemory-01g-r7d5.it.md) PASS formale, 496/496 candidati, 17/17 esecuzioni, 17 HeapTrc senza blocchi non liberati. [R7D6](evidence/2026-12-12-restmemory-01g-r7d6.it.md) 36/36 workload, 30 misure, PASS. [Stato corrente](../PROGRESS.it.md), prossimo R7E non implementato/eseguito.

## R7E verificato

[R7E](evidence/2026-12-12-restmemory-01g-r7e.it.md): 30/30 compilazioni, 40/40 esecuzioni native, 1370/1370 asserzioni, 40 HeapTrc senza blocchi non liberati, exit 0. Conservati i precedenti errori di orchestrazione. [Stato corrente](../PROGRESS.it.md): preparazione segnalazioni upstream.
