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

Archivi build/evidence/SCALE-01A-*.tar.xz e checksum. [Evidenze verificate](../../docs/evidence/2026-12-13-scale-01a.it.md): 186 asserzioni native, HeapTrc zero, 95.130.394 risposte corrette misurate. Sorgente qualificato 45861e15. Restano aperti coda writer, journal analytics ASYNC/DURABLE, fault in-flight, carico misto prestazionale, generatore indipendente, VM e capacità sostenuta. Non modificare i prodotti.

## Prossimo confronto storage

`python3 scripts/qualify-scale-01.py --profile compare --connections 256 --client-threads 2` aggiunge 12 prove seriali matched per MEMORY/RESIDENT/SQLITE, RTL/SERVER, 64 e 256 connessioni, async 1x4, 50k link e stessa chiave. Runner eseguito con esito funzionale PASS; [risultati esplorativi](../../docs/evidence/2026-12-13-scale-01a-compare.it.md), altre attività CPU sui desktop della workstation. Nessuna classifica prestazionale definitiva; nessuna modifica Pascal. Non dimostra ancora contesa o saturazione.

## SCALE-01B candidato

[Contratto di concorrenza](CONCURRENCY.md). Default `critical`; argomento finale CLI `rw` per resident/memory. Prima `python3 scripts/qualify-scale-01.py --profile concurrency`; dopo review funzionale opzionale `--profile lock-screen --connections 256 --client-threads 2`. Evidence SCALE-01B-*.tar.xz e checksum. Candidato NON ESEGUITO; risultati SCALE-01A riferiti ai commit precedenti.

## SCALE-01C1 candidato

[Contratto analytics ASYNC](ANALYTICS.md). Coda nativa bounded di record managed, singolo writer batch e SQLite separato. HTTP 302 conferma ammissione RAM, non durabilità; saturazione 503. `python3 scripts/qualify-scale-01.py --profile analytics` verifica funzionalità e produce evidence SCALE-01C1-*.tar.xz. Candidato NON ESEGUITO; DURABLE e replay ancora aperti.

## SCALE-01C2 candidato

[Journal durevole](DURABLE.md), `python3 scripts/qualify-scale-01.py --profile durable`. C1 PASS riferito. C2 NON ESEGUITO. Schema fixture v2 separato; modello crash processo, non perdita del disco.
