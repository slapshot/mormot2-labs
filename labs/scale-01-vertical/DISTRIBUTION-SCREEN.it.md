# SCALE-01D4A — Screening distribuzioni delle chiavi

Stato: CANDIDATO / NON ESEGUITO. [Contratto completo](DISTRIBUTION-SCREEN.md).

`python3 scripts/qualify-scale-01.py --profile distribution-screen --client-threads 2`

Quattro celle fresh: 50k e 1M link, uniforme/Zipf discreta con esponente 1. RTL, RESIDENT, RW finalista, DURABLE deferred, POLL, pool4, 64 connessioni, due thread wrk, WAL/FULL, coda4096, warmup5s e misura10s. Seed deterministici per thread, contatori rank1/top100/top1000 e controllo ampio rispetto alle frazioni teoriche. Closed-loop, non rate offerto fisso; costo generatore Lua diverso dal caso chiave fissa.

64 richieste esatte per cella, chiavi distinte (inclusi estremi), Location e ID verificati e riconciliati in SQLite. Durante wrk oracle di dominio Location/ID/status e contabilità aggregata, non associazione individuale richiesta-risposta. Verifica integrità catalogo e analytics, tutti i link canonicali, sequenze contigue, payload nel dominio, journal vuoto, pending e limiti. Le wave esatte non entrano nel throughput misurato.

Una build RTL, nessun cambio Pascal, non ripetiamo native/HeapTrc/crash precedenti; evidenze D3D storiche. 60s nominali di carico oltre setup/SQL/compressione; startup misurato separatamente. Una ripetizione, nessuna qualifica capacità o scelta produttiva. Archivi SCALE-01D4A-distribution-screen-* in build/evidence. D4B carico misto/rate controllati e D5 aperti.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d4a.it.md). Screening completo, capacità non qualificata.
