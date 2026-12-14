# SCALE-01D3A — Dimensionamento del pool HTTP

Stato: CANDIDATO / NON ESEGUITO. [Contratto completo](POOL-SCREEN.md).

Otto prove seriali DURABLE RTL: pool 4/8/16/32, 64/256 connessioni, RESIDENT 50k chiave l1, critical, un listener async, coda 4096, batch max 128, deadline 5 ms, polling 1 ms, WAL/FULL. Ordine pool invertito nel secondo gruppo. Warmup 10 s, misura 20 s, due thread wrk. Baseline pool 4 ripetuta nel nuovo ambiente. Unica modifica Pascal: limite CLI a 32 esclusivamente con un listener async DURABLE; altrimenti resta 16. Nessun cambiamento ACK, waiter, storage o lock.

`python3 scripts/qualify-scale-01.py --profile pool-screen --client-threads 2`

Riuso oracle D2, regressioni native, HeapTrc, wire base, campioni CPU/memoria/backlog e verifica SQL aggregata dopo drain. Slot Linux previsti 3/7/15/31 dal sorgente upstream; thread processo campionati, non misura diretta di callback attive. Verificare crescita batch/throughput e costo di latenza/CPU; non qualificare capacità sostenibile o policy produttiva. D3B notifiche, D3C lock e D3D eventuale risposta differita restano distinti. Archivi e SHA256 in build/evidence.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d3a.it.md). Screening completo, capacità non qualificata.
