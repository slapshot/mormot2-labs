# RESTMEMORY-C4-02B — Riutilizzo del prefisso pulito durante il capture

**Stato: implementato, NON QUALIFICATO.** Commit candidato framework: `4057ba7ec219c60e0e183d0115647e35c4698cb1` su `research/restmemory-c4-02b`.

## Ipotesi

Quando non ci sono cancellazioni pendenti, `CaptureTrackedChanges` esegue sotto un unico `StorageLock` la scansione che individua il primo record con una mask dei campi tracked non nulla. I record precedenti a `firstDirty` sono quindi certamente puliti e nessuna mutazione dello storage può renderli dirty prima che il capture rilasci il lock.

Il pass di discovery degli Add parte già da `firstDirty`. Il pass degli Update parziali e quello finale di azzeramento delle mask ripartono invece dall'inizio. Farli partire entrambi da `firstDirty` evita di attraversare nuovamente due volte il prefisso già verificato pulito.

In presenza di cancellazioni pendenti, la scansione di discovery viene saltata e `firstDirty` resta zero; tutti i cicli mantengono quindi il comportamento originale sull'intero intervallo.

## Modifica esatta

In `CaptureTrackedChanges` sono stati aggiunti due incrementi del puntatore:

1. Prima della scansione degli Update parziali: `inc(p, firstDirty)`.
2. Prima dell'azzeramento delle mask tracked, dopo la pubblicazione del payload e degli esiti attesi: `inc(p, firstDirty)`.

Non sono stati introdotti nuovi campi, collezioni, allocazioni, hook sul percorso di mutazione, confini dei lock, ordine del batch, formato payload, comportamento retry o API pubbliche. Il candidato modifica soltanto `src/orm/mormot.orm.storage.pas`.

## Argomento di correttezza

La scansione del prefisso pulito e i due cicli accorciati vengono eseguiti sotto lo stesso storage lock. Nessuna mutazione pubblica o interna dello storage può alterare un record del prefisso tra discovery e cicli accorciati. Il percorso con cancellazioni usa `firstDirty=0` e rimane invariato. L'ordine Add-before-Update non cambia. Il suffisso viene ancora esaminato per intero e vengono azzerate soltanto le mask catturate.

Le prove native esistenti di Lab 53E coprono record dirty first/middle/last, aggiornamenti consecutive/sparse/dense, ordine misto delete/add/update, retry, callback reentrant e lifecycle dei batch unresolved.

## Piano di qualificazione

- C4-01 baseline: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`.
- C4-02B candidato: `4057ba7ec219c60e0e183d0115647e35c4698cb1`.
- Branch Labs: `feature/lab-restmemory-c4-02b`; commit sorgente benchmark `05858a54e9f58eb3ce92b327a66bb7d2e0046190`; commit runner qualificazione `f46ca0fedf550f245e13d8542415066d9bebb03b`; head documentale `31319dc6d2241695f6f4b15ea98350cbdad3c16c`.
- Gate nativo: 13 probe, 427 asserzioni per build/profilo; baseline e candidato; build debug e benchmark; HeapTrc in debug. Totale atteso: 1.708 asserzioni, 52 esecuzioni probe e 26 report HeapTrc.
- Gate prestazionale: 1k/10k/100k righe, un warmup e 24 coppie abbinate per dimensione. Sei permutazioni bilanciano l'ordine first/middle/last; l'ordine sparse head/tail si alterna. Stessi FPC, SQLite, allocator e dipendenze statiche.
- Report di mediane assolute, variazioni percentuali paired candidato/baseline, IQR inclusivo, conteggi direzionali e VmHWM. Un guadagno sparse-tail da solo non basta: first-dirty e dense non devono subire regressioni materiali.

## Criterio decisionale

Accettare soltanto se tutti i probe nativi e HeapTrc passano, tutti gli oracoli SQL sul payload passano e i risultati paired mostrano un guadagno ripetibile negli workload sparse senza regressioni materiali su first-dirty, dense, cancellazioni o memoria. Altrimenti modificare o scartare il candidato. Questo gate non autorizza merge, push upstream o integrazione prodotto.
