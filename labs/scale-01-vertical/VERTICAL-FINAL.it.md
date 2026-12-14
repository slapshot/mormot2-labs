# SCALE-01D4B/D5 — Carico misto e gate locale a rate offerto

Stato: ESEGUITO / NESSUN RATE SOSTENIBILE QUALIFICATO. Protocollo storico. [Contratto completo](VERTICAL-FINAL.md).

`python3 scripts/qualify-scale-01.py --profile vertical-final --client-threads 2`

Una build RTL, nessun cambio Pascal, nessuna ripetizione native/HeapTrc/SERVER/crash già eseguiti. D4B: quattro celle da 1M link, Zipf1, critical/RW poi RW/critical, DURABLE deferred/POLL, pool4, 64 connessioni, 5s/10s. Writer indipendente max50 cicli/s, alterna l1 v1/1 e v2/1, POST204 e GET302 esatto dopo ogni ACK con ID riconciliato in SQLite. Oracle wrk di dominio, wave esatta separata. Selezione automatica fra policy senza errori/rifiuti/incertezza e con progresso writer; preferenza >=40/s in entrambe le ripetizioni e warmup, poi p99 peggiore minore e throughput minimo maggiore. Nessuna scelta produttiva.

D5: fixture 1M Zipf1 read-only con lock finalista, stesso DURABLE deferred/POLL. Generatore stdlib asyncio indipendente dal completamento, coda client 256, 64 connessioni, deadline monotona dal tempo programmato, drop espliciti. Verifica esatta di ogni 302 e join SQLite di tutti gli ID osservati. Ramp 2k/4k/6k/8k, 5s+10s ciascuno, stop al primo FAIL, fallback 1k. Tre ripetizioni del candidato; al primo fallimento prova una sola volta il rate dimezzato (minimo 250 req/s), con tre ripetizioni e soak; nessuna ricerca illimitata. Soak solo se tutte le ripetizioni passano. Gate conservativo: tutti gli offerti osservati come 302 corretti, zero incertezze/errori campionamento, p95<=10,5ms e p99<=25ms, backlog campionato stabile e drain, SQL finale. Exit3 con evidenze se nessun rate qualificato. Il generatore condivide la workstation: possibile limite client.

HOME breve: 5s+20s x3, 5s+60s soak, massimo 260s nominali complessivi di carico (setup/SQL/archivio aggiuntivi). `--d5-full` mantiene protocollo 15s+60s x3 e 15s+600s soak. Per evitare ripetere D4B: `--profile rate-final --d5-policy rw --d5-full` sostituendo rw con il finalista effettivo. Il pass breve non equivale alla durata completa; nemmeno il pass lungo locale qualifica host isolato o capacità mixed. Gate lifecycle deferred, storage fault e distribuzione orizzontale restano aperti. Archivi SCALE-01D4B-D5-vertical-final-* / SCALE-01D5-rate-final-*.


Eseguito HOME: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d4b-d5.it.md). D4B completo, RW finalista, D5 capacità non qualificata. Prossimo D5 autonomo.


Eseguito standalone su Omarchy negozio: [evidenze D5](../../docs/evidence/2026-12-14-scale-01d5-rate-final-shop.it.md). Rampa 2k PASS, ripetizione 2k FAIL per 64 scadenze pre-invio client; fallback 1k FAIL per latenza e drop client. Nessun soak e nessun rate sostenibile qualificato. 149347 ID riconciliati indipendentemente; entrambi i DB integri. D4B non ripetuto.


## SCALE-01D5E — generatore LAN separato

Il D5 locale non ha qualificato la capacità: il generatore sullo stesso host ha avuto drop nella coda client bounded. D5E sposta soltanto il generatore su un secondo host LAN privata e conserva la baseline server SQLite qualificata. [Contratto D5E](D5E-REMOTE.it.md). Eseguito: [evidenza D5E](../../docs/evidence/2026-12-14-scale-01d5e-remote.it.md). Nessun rate remoto qualificato; DB/log server mancanti nell'archivio finale. Non ripetere invariato.
