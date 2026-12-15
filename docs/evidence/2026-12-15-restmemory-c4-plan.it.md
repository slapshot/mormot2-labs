# RESTMEMORY-UPSTREAM-01C-C4 — Studio di refactoring e ottimizzazione

**Stato: PIANIFICATO. Per C4 non sono ancora state eseguite modifiche al framework, compilazioni, test o benchmark.**

## Obiettivo

C4 è un nuovo candidato isolato, derivato dal comportamento qualificato di C3. Vogliamo verificare se una decomposizione attenta di `TRestStorageInMemory.TrackChangesAndFlush` possa rendere visibili opportunità di ottimizzazione e migliorare la manutenibilità senza indebolire il contratto di recupero degli errori introdotto da C1.

C3 resta congelato ed è la baseline di confronto. C4 non deve modificarlo né sostituirlo in-place.

## Provenienza esatta

- Branch Labs: `feature/lab-restmemory-c4`, creato da `feature/lab-restmemory-01` alla revisione `3d8096ea40324e5db1ae89ef266d1e51782d264a`.
- Revisione sorgente Labs usata da C3-R1: `512f0f37d4a5366a96896b997746f9db0e14fe46`.
- Baseline ufficiale mORMot2: `80bfb37efa3dadca3d91ba789af220b55e46dc87`.
- Candidato locale C1: `0b6e475c8411e7528cd336cc32c22faa8b68553d`.
- Candidato locale C2: `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`.
- Candidato locale C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`.
- SHA-256 di `mormot.orm.storage.pas` in C3: `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`.
- [Evidenza C3-R1](2026-12-14-restmemory-upstream-01c-c3-r1.it.md).

I commit framework C1/C2/C3 sono revisioni candidate locali, non pin di release upstream. Il commit C3 non è disponibile nel repository pubblico Labs. Inoltre, l'inventario locale attuale segnala come mancanti i commit ufficiale e C3 nei checkout del framework esaminati. Il recupero esatto delle sorgenti è quindi un prerequisito bloccante.

## Gate C4-00 — recupero sorgenti e baseline immutabile

1. Recuperare il commit ufficiale esatto da `synopse/mORMot2`, verificandone SHA e parent.
2. Individuare il diff C3 archiviato, il worktree conservato o il file sorgente esatto. Non ricostruire C3 dagli estratti del paper.
3. Verificare il file C3 rispetto allo SHA-256 indicato e controllare tutti i pin pertinenti.
4. Identificare launcher FPC, libreria e source ID SQLite, sorgenti Labs e script usati in C3-R1.
5. Se non è possibile recuperare il sorgente C3 esatto, fermarsi e documentare il blocker. Non creare un sostituto ipotetico.

Tutti i worktree locali del framework devono stare sotto `~/MyProjects/Dev-Projects/worktrees/`. Non modificare i checkout mORMot2 condivisi né la baseline C3.

## Gate C4-01 — solo refactoring strutturale

Prima realizzare un refactoring che preservi il comportamento, senza ottimizzazioni algoritmiche. Responsabilità da valutare sul sorgente effettivo:

- ammissione e validazione dello stato del flush;
- cattura di delete, add e update sotto il lock dello storage;
- ownership e pubblicazione dello snapshot;
- invio e validazione dei risultati per operazione fuori dal lock;
- finalizzazione e lifecycle dello snapshot irrisolto.

Sono responsabilità da valutare, non nomi obbligatori di metodi. Estrarre un helper solo quando possiede un'invariante o una fase di lifecycle distinta. Evitare wrapper di puro inoltro, copie inutili, transizioni ripetute del lock e modifiche implicite all'ownership.

Preservare e testare esplicitamente:

- ordine delete prima di add/update e add prima di update;
- raggruppamento multi-insert;
- snapshot trattenuto e risoluzione esplicita di C1;
- nessun retry cieco dopo un acknowledgement incerto;
- durata dei puntatori agli oggetti residenti e confini di StorageLock;
- esclusione dei flush sovrapposti, callback rientranti e comportamento durante distruzione/riconfigurazione.

C4-01 è un esperimento di controllo: stessa semantica, stessi input, stessi test e stesso harness benchmark di C3. Se il solo refactoring regredisce sul comportamento o peggiora sensibilmente le prestazioni, va respinto o corretto prima di procedere.

## Gate C4-02 — ipotesi di ottimizzazione isolate

Solo dopo il PASS di C4-01, verificare una sola ipotesi per commit:

1. **Ricerca dei record dirty:** misurare il costo della scansione iniziale introdotta da C3, soprattutto con un solo record modificato vicino alla fine di uno storage grande. Confrontare alternative senza presumere che un nuovo indice sia conveniente.
2. **Scansioni e batching:** verificare se la cattura di Add e Update possa evitare scansioni ridondanti mantenendo l'ordine del batch e il multi-insert. Misurare array temporanei e allocazioni.
3. **Metadati dirty:** valutare contatori/indici mantenuti solo dopo aver individuato tutti i percorsi di modifica e azzeramento. Il benchmark deve includere il costo aggiuntivo su ogni scrittura.
4. **Creazione batch e durata del lock:** misurare costo di costruzione/allocazione e tempo sotto StorageLock. Non spostare operazioni oltre il confine del lock senza dimostrare lifetime e consistenza.
5. **Decomposizione in metodi:** misurare costo delle chiamate ai metodi privati e del passaggio dei dati; la sola leggibilità non dimostra un miglioramento prestazionale.

C4 non comprende code speculative, journal, worker in background, API pubbliche o integrazione nei prodotti.

## Qualificazione

Usare i test nativi TSynTestCase/TSynTests già disponibili e gli oracle SQL indipendenti. Separare build debug/HeapTrc e release/benchmark.

Casi funzionali obbligatori: storage pulito, primo/centrale/ultimo record dirty, update sparsi e massivi, add, delete, flush solo delete, batch misti, eccezioni durante la cattura, rifiuto pre-SQL, errore parziale per operazione, acknowledgement perso, scritture concorrenti durante l'invio, tentativi di flush sovrapposti e finalizzazione/distruzione.

Confrontare ufficiale, C1, C2, C3 e ogni candidato C4 accettato usando la stessa toolchain e gli stessi workload. Usare 1k/10k/100k record e ordini di esecuzione abbinati. Registrare latenze assolute, variazioni appaiate, IQR, peak RSS del processo, durata dei lock, allocazioni quando misurabili, provenienza CPU/toolchain e stato effettivo del DB di destinazione. Non aggregare sessioni diverse.

C4 è riuscito solo se le invarianti di correttezza e lifecycle restano intatte e ogni miglioramento dichiarato è ripetibile e sostenuto dalle misure. Se nessun candidato supera C3 sui workload rappresentativi, conservare C3 senza forzare un'ottimizzazione.

## Vincoli

- Nessun push a monte su `synopse/mORMot2`.
- Nessun merge in `dev` o `main` di Labs.
- Nessuna modifica a Heartbeat o altri consumatori.
- Nessun aggiornamento di toolchain o SQLite.
- Non pubblicare log grezzi, percorsi locali, archivi privati o segreti specifici della macchina.
- Aggiornare entrambi i progress file e aggiungere evidenze datate dopo ogni gate completato. Conservare anche i tentativi falliti.

