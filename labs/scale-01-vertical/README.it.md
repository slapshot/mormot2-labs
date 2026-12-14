# SCALE-01 — Scalabilità verticale

[English](README.md) · [Specifica](SPEC.md) · [Protocollo](BENCHMARK.md) · [Registro](PROGRESS.md)

## SCALE-01A — qualificazione funzionale e screening locale PASS

Primo incremento: server HTTP sincrono/asincrono, più listener async con hsoReusePort, indice residente mORMot2 e lookup SQLite indicizzato. Un solo catalogo condiviso fra listener, accessi serializzati da una sezione critica per stabilire una baseline conservativa. Modalità memory immutabile; resident ricostruita da SQLite WAL/FULL; sqlite con una connessione e query parametrizzate. Le mutazioni persistenti sono pubblicate dopo commit e prima di HTTP 204; eventuali eccezioni rendono il catalogo non-ready fino al riavvio. Non equivale ancora a una coda single-writer asincrona né a un cluster.

Solo loopback, fixture sintetiche e destinazioni https://example.invalid/. Endpoint /health, /ready, /plain, /r/{code}, /metrics. POST /links accetta quattro campi ASCII separati da tab: codice, destinazione sintetica, scadenza Unix (0 = mai), attivo (0/1); upsert 204. In memory risponde 409. I contatori indicano risoluzioni/mutazioni interne, non consegne HTTP o analytics. Nessun accesso a servizi reali.

```bash
python3 scripts/qualify-scale-01.py --profile smoke
python3 scripts/qualify-scale-01.py --profile screen --connections 64 --client-threads 2
```

Impostare MORMOT_DIR, FPC_BIN 3.2.5 e opzionalmente LAB_MORMOT_SHA. Smoke: build separate RTL debug/HeapTrc, RTL release, SERVER release, suite native, oracle HTTP, letture concorrenti, listener multipli, commit/pubblicazione, crash dopo ACK e riapertura con oracle SQLite. Screen opzionale: wrk con verifica Lua delle risposte, plaintext/chiave fissa, closed-loop locale, 18 prove da 10 s warmup + 20 s misura. Non misura ancora capacità sostenuta a ciclo aperto o distribuzioni uniformi/Zipf. Se manca wrk, nessuna installazione automatica.

Archivi build/evidence/SCALE-01A-*.tar.xz e checksum. [Evidenze verificate](../../docs/evidence/2026-12-13-scale-01a.it.md): 186 asserzioni native, HeapTrc zero, 95.130.394 risposte corrette misurate. Sorgente qualificato 45861e15. Campagna A storica con analytics OFF. C1/C2 hanno poi qualificato ASYNC/DURABLE nello scope locale. Restano aperti coda writer link, ulteriori guasti storage, carico misto, generatore indipendente, VM e capacità sostenuta. Non modificare i prodotti.

## Prossimo confronto storage

`python3 scripts/qualify-scale-01.py --profile compare --connections 256 --client-threads 2` aggiunge 12 prove seriali matched per MEMORY/RESIDENT/SQLITE, RTL/SERVER, 64 e 256 connessioni, async 1x4, 50k link e stessa chiave. Runner eseguito con esito funzionale PASS; [risultati esplorativi](../../docs/evidence/2026-12-13-scale-01a-compare.it.md), altre attività CPU sui desktop della workstation. Nessuna classifica prestazionale definitiva; nessuna modifica Pascal. Non dimostra ancora contesa o saturazione.

## SCALE-01B — regressioni funzionali incluse in C2

[Contratto di concorrenza](CONCURRENCY.md). Default `critical`; argomento finale CLI `rw` per resident/memory. Prima `python3 scripts/qualify-scale-01.py --profile concurrency`; dopo review funzionale opzionale `--profile lock-screen --connections 256 --client-threads 2`. Evidence SCALE-01B-*.tar.xz e checksum. Gate originale PASS riferito, regressioni verificate in C2; confronto prestazionale lock aperto. Risultati SCALE-01A riferiti ai commit precedenti.

## SCALE-01C1 — ASYNC

[Contratto analytics ASYNC](ANALYTICS.md). Coda nativa bounded di record managed, singolo writer batch e SQLite separato. HTTP 302 conferma ammissione RAM, non durabilità; saturazione 503. `python3 scripts/qualify-scale-01.py --profile analytics` verifica funzionalità e produce evidence SCALE-01C1-*.tar.xz. Gate originale PASS riferito; regressioni ASYNC e perdita ammessa dopo crash verificate in C2.

## SCALE-01C2 — PASS funzionale locale verificato

[Journal durevole](DURABLE.md), `python3 scripts/qualify-scale-01.py --profile durable`. C1 PASS riferito. C2 verificato: 579/579 asserzioni, HeapTrc zero, 400/400 ACK preservati per allocatore dopo crash del processo e quattro finestre controllate. [Evidenze](../../docs/evidence/2026-12-13-scale-01c2.it.md). Capacità NON ESEGUITA. Schema fixture v2 separato; modello crash processo, non perdita del disco.


SCALE-01D1 candidato (NON ESEGUITO): [contratto e gate di osservabilità](OBSERVABILITY.it.md). Nessun risultato di capacità.


D1 PASS funzionale locale, [evidenza recuperata verificata](../../docs/evidence/2026-12-13-scale-01d1.it.md). Capacità NON ESEGUITA.


D2 candidato: [screening capacità](CAPACITY-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile capacity-screen --client-threads 2`. NON ESEGUITO.


D2 [risultati screening verificati](../../docs/evidence/2026-12-14-scale-01d2.it.md); capacità non qualificata.


D3A candidato (NON ESEGUITO): [dimensionamento pool HTTP](POOL-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile pool-screen --client-threads 2`.


D3A [screening pool verificato](../../docs/evidence/2026-12-14-scale-01d3a.it.md); capacità non qualificata.


D3B candidato (NON ESEGUITO): [notifica watermark](WAIT-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile wait-screen --client-threads 2`. Poll default; argomento CLI finale DURABLE opzionale `event`.


D3B [screening notifiche verificato](../../docs/evidence/2026-12-14-scale-01d3b.it.md); EVENT PASS funzionale, POLL default, capacità NON QUALIFICATA.


D3C candidato (NON ESEGUITO): [screening lock catalogo misto](MIXED-LOCK-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile mixed-lock-screen --client-threads 2`.


D3C [screening lock misto verificato](../../docs/evidence/2026-12-14-scale-01d3c.it.md); RW finalista, critical default, capacità non qualificata.


D3D candidato (NON ESEGUITO): [risposta HTTP differita](DEFERRED-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile deferred-screen --client-threads 2`. Default blocking invariato.


D3D [spike risposta differita verificato](../../docs/evidence/2026-12-14-scale-01d3d.it.md); PASS locale, deferred finalista, blocking default, capacità non qualificata.


D4A candidato (NON ESEGUITO): [screening distribuzioni](DISTRIBUTION-SCREEN.it.md), `python3 scripts/qualify-scale-01.py --profile distribution-screen --client-threads 2`.


D4A [screening distribuzioni verificato](../../docs/evidence/2026-12-14-scale-01d4a.it.md); capacità non qualificata.


D4B/D5 candidato (NON ESEGUITO): [gate finalisti verticale](VERTICAL-FINAL.it.md), `python3 scripts/qualify-scale-01.py --profile vertical-final --client-threads 2`. D5 autonomo/completo opzionale.


[Evidenze D4B/D5 HOME](../../docs/evidence/2026-12-14-scale-01d4b-d5.it.md): D4B completo, D5 capacità NON QUALIFICATA.


[D5 standalone negozio](../../docs/evidence/2026-12-14-scale-01d5-rate-final-shop.it.md): persistenza verificata, capacità locale NON QUALIFICATA; nessun soak.


D5E candidato (NON ESEGUITO): [generatore LAN separato](D5E-REMOTE.it.md), telemetria processo/storage server, driver asyncio remoto e verificatore SQLite offline. Launcher sul server con SQLite qualificata, client su seconda macchina Linux LAN privata. `--full` esegue 3x60s e soak 600s.
