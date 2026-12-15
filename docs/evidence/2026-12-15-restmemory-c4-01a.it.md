# RESTMEMORY-C4-01A — PASS verificato (confronto strutturale)

15 dicembre 2026. [Evidenza inglese e tabella completa](2026-12-15-restmemory-c4-01a.md).

Archivio SHA-256 `e1d2858fd8a6aae7991c9cf1e223e1fa2aff6d6d5d2209cadc1a9f8017d1d00b` verificato. Runner identico a quello distribuito, exit 0. Quattro build riuscite (73 warning e 110 note ciascuna), 44 esecuzioni native, 1196/1196 asserzioni (598 per variante), 22 HeapTrc debug senza blocchi residui, 150 processi benchmark (144 misurati + 6 warmup), 15 righe aggregate ricalcolate indipendentemente. Verificati anche i source ID SQLite e l'ordine alternato. Pin reali di FPC e SQLite corrispondenti.

| Workload | 1k % | 10k % | 100k % |
|---|---:|---:|---:|
| Insert | +0,548 | +0,667 | -0,084 |
| Sparse | -2,128 | -1,707 | -0,287 |
| Dense | +0,586 | -0,179 | -0,005 |
| Idle100 | -0,413 | -1,272 | -0,696 |
| HWM | -0,019 | -0,258 | 0,000 |

Mediane delle variazioni appaiate C4/C3, 24 coppie misurate per dimensione. A 100k tutti gli IQR includono zero. Nessuna regressione sistematica osservata in questa sessione, nessuna dimostrazione di equivalenza statistica o speedup. SQLite in memoria, RTL/O2, Ryzen 9 6900HX, temperatura CPU prima/dopo 65,6/77,0 C. HWM RSS del processo, non allocazioni. Non misurati lock, costo scritture, contesa, rete o durabilità.

C3 `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`; C4 `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`; Labs eseguiti `512f0f37d4a5366a96896b997746f9db0e14fe46`. SHA-256 binario release C3 `8eaca32dc220c290b547825d51118317c76b5163d8681f12f7b637d40c6d0f51`, identico al C3-R1 storico; C4 `b98f0f91f1f4f8b8021672541eb2d904f136999524dcdbf0dd54dd02ba4419d6`. Hash registrati nei log, binari non allegati. Pin completi nella versione inglese.

**C4-01A PASS, C4-01 ancora aperto.** C4-01B pianificato: recuperare archivio C3-R1 originale e probe edge storico (21 asserzioni), estendere test nativi comparativi su posizioni dirty, batch misti, rientranza callback, riconfigurazione, eccezioni invio/finalizzazione e lifecycle supportato. Verificare esatti effetti SQL, nessun invio vuoto, ordine e ownership. Qualificare regressioni ufficiali headless disponibili; separare misure lock/write-cost dalle latenze release. Nessuna distruzione concorrente di un oggetto vivo senza contratto esplicito. Non iniziare C4-02 prima della chiusura C4-01. Nessuna modifica framework, merge o push upstream in questo gate; evidenze grezze private.
