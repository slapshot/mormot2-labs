# SCALE-01D3C — Screening lock catalogo con letture e scritture

Stato: CANDIDATO / NON ESEGUITO. [Contratto](MIXED-LOCK-SCREEN.md).

`python3 scripts/qualify-scale-01.py --profile mixed-lock-screen --client-threads 2`

Quattro celle seriali: RTL, analytics OFF, RESIDENT 50k, pool4, 64 connessioni, due thread wrk; critical/RW e RW/critical, warmup 5s e misura 10s. Chiave calda mutabile l1, un writer Python con massimo 50 cicli/s, senza recupero ritardi; POST 204 seguito da GET esatto prima della mutazione successiva. Letture concorrenti possono osservare entrambi i target validi; nessuna prova temporale per ogni singola lettura. Misuriamo throughput/latency lettori, write ACK/s, percentili e massimo delle mutazioni, intervallo massimo fra ACK. Il writer ha una finestra propria leggermente diversa da wrk. Contatori, chiave stabile, integrità SQLite e target finale esatto dopo stop. Conserviamo storia writer e campioni procfs. Non è un rapporto fisso read/write, né misura isolata del lock o prova di assenza starvation.

Gate breve: una build RTL release, suite nativa completa e wire mirato RESIDENT per entrambe le policy, con crash/reopen e oracle SQL. Nessuna modifica Pascal; debug HeapTrc e SERVER restano evidenze storiche D3B, non rieseguiti. Un minuto nominale di carico lettori, esclusi build e gate. Nessuna scelta produttiva o capacità qualificata. Archivi SCALE-01D3C-mixed-lock-screen-* in build/evidence. D4 distribuzioni e rate controllati, D5 capacità, gate analytics e risposta differita distinti.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d3c.it.md). Screening completo, capacità non qualificata. RW finalista D4, critical default.
