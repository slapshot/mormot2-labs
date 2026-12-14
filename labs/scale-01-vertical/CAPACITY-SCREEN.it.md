# SCALE-01D2 — Screening di capacità closed-loop

Stato: CANDIDATO / NON ESEGUITO. [Contratto completo](CAPACITY-SCREEN.md). Nessun cambiamento Pascal rispetto a D1.

`python3 scripts/qualify-scale-01.py --profile capacity-screen --client-threads 2`

12 prove seriali: OFF/ASYNC/DURABLE, RTL/SERVER, 64/256 connessioni, RESIDENT 50k, chiave fissa l1, critical, async 1x4, coda 4096, 10 s warmup e 20 s misura. Loopback senza TLS. Il nuovo oracle distingue 302 corretti, 503 senza header di conferma ed errori semantici/trasporto. Latenze wrk di tutte le risposte; non solo 302. I contatori distinguono rifiuto ammissione da conferma incerta. Campioni procfs e backlog, delta batch/transazioni/attesa e drain; massimi cumulativi per run.

Dopo stop, SQLite verifica integrità, namespace, payload fisso, sequenze contigue, count e journal vuoto. Le risposte osservate sono limitate dai contatori server; nessuna prova di riconciliazione di ogni ID HTTP. Il confine warmup/misura non è una barriera rigida. Non è capacità sostenibile qualificata, né confronto definitivo allocatori, né prova di recovery. Archivi e SHA256 sotto build/evidence; dati grezzi privati. D3–D5 aperti.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d2.it.md). Screening completo, capacità non qualificata.
