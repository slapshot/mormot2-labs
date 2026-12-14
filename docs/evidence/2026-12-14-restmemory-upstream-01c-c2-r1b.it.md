# RESTMEMORY-UPSTREAM-01C-C2-R1B — PASS verificato

14 dicembre 2026 · [Evidenza inglese e tabella completa](2026-12-14-restmemory-upstream-01c-c2-r1b.md).

C2 è un tentativo sperimentale di ottimizzazione di C1: l'array degli esiti attesi viene dimensionato per le cancellazioni note e cresce geometricamente in funzione degli INSERT/UPDATE catturati, entro il massimo possibile. La sequenza di cattura, pubblicazione, invio e risoluzione non cambia. R1 bloccato in preflight per manifest storico assente; R1B con hash espliciti, nessun errore funzionale osservato in R1.

**Risultati osservati:** 598/598 asserzioni, 22/22 esecuzioni debug/release, 11/11 HeapTrc senza blocchi residui, 171 processi benchmark, exit 0. Checksum, riepiloghi e statistiche ricalcolati indipendentemente da tutti i log: coincidenti. 18 terne misurate e una di warmup per cardinalità, sei permutazioni ripetute tre volte; FPC 3.2.5 RTL, release O2, SQLite 3.54.1 alt1 in memoria.

A 100.000 record, variazione mediana per coppia C2 rispetto a C1: insert +0,080%, sparse −4,805%, dense −0,004%, idle100 −9,938%, HWM −1,800%. Rispetto all'ufficiale: +7,508%, +15,063%, +1,341%, +2,058%, +11,919%. Tabelle assolute, IQR e limiti nella nota inglese. A 1k/10k i miglioramenti non sono uniformi. Nessuna garanzia di durabilità a crash, prestazioni concorrenti o readiness produttiva.

## Pin

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C1 (local): `0b6e475c8411e7528cd336cc32c22faa8b68553d`
- C2 (local, direct C1 child): `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`
- Executed Labs: `512f0f37d4a5366a96896b997746f9db0e14fe46`
- Archive SHA-256: `85c44b3de343d24f01d883502ba5e71a7531efc57249de9a6d36bd1e620c208e`
- C2 storage unit SHA-256: `b0423d626b1f6682f0b553ead17ffcbe4333a920e551e6af4782159afa94f5f8`
- C2 release binary SHA-256: `43361e26ebbe555cdfa86c0fe39745f8a273f215309011e138319f64e256bc69`

## Prossimo gate

C3 esplora esclusivamente il percorso di cattura pulito: scansione sotto lock prima di costruire il batch se non vi sono cancellazioni, uscita su storage senza dirty, riuso del prefisso per il solo passaggio INSERT. UPDATE e contratto C1/C2 invariati. Costruttore spostato sotto lock: rientranza e lifecycle ancora da approfondire. Runner C3-R1 predisposto e controllato staticamente, non eseguito: 640 asserzioni previste (598 + 42 edge), 300 processi benchmark a quattro varianti, 13 report HeapTrc attesi. Poi suite ufficiale completa disponibile sulla piattaforma, sulla baseline e sul candidato selezionato, stessa configurazione e distinzione esplicita di dipendenze/skip/fallimenti baseline. Restano aperti regressioni A/B/D indipendenti, test estesi Labs, Debian, benchmark tail su grandi cardinalità e revisione lifecycle. Aggiornare PDF e grafici solo con i risultati reali. Nessun merge o pubblicazione sul forum; evidenze grezze private.
