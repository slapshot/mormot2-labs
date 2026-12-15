# RESTMEMORY-UPSTREAM-01C-C4 — Recupero e primo candidato strutturale

15 dicembre 2026. **Recupero sorgenti PASS; candidato C4-01 implementato, NON ESEGUITO.**

## Provenienza e sorgenti congelate

Recuperati i commit framework originali sulla workstation usata per C3; le precedenti ricerche erano sull'altra macchina. Verificato il checksum C3 e un bundle Git locale con storia completa e quattro ref (SHA-256 `f3b36a5f09d84b77709e68ff7b1e90d6101f3c861ab4bc675577f370c6b723b3`). Push atomico dei riferimenti originali sul fork personale, verificato anche direttamente via GitHub. Evidenze grezze private.

- [Official](https://github.com/slapshot/mORMot2/commit/80bfb37efa3dadca3d91ba789af220b55e46dc87)
- [C1](https://github.com/slapshot/mORMot2/commit/0b6e475c8411e7528cd336cc32c22faa8b68553d)
- [C2](https://github.com/slapshot/mORMot2/commit/83dcba688640c8632d0f9fa082faab9ed1ce5f8e)
- [C3](https://github.com/slapshot/mORMot2/commit/e2b75fd6530e1cbe865f0d740ac51875595d7bd0)

Branch congelati `research/restmemory-official`, `research/restmemory-c1`, `research/restmemory-c2`, `research/restmemory-c3`. C3: tre commit avanti rispetto all'ufficiale, zero indietro, unica unit modificata. SHA-256 C3 ricalcolato indipendentemente sui byte scaricati da GitHub (208340 byte): `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`, identico all'originale. Nessuna ricostruzione.

## C4-01

Branch framework [research/restmemory-c4](https://github.com/slapshot/mORMot2/tree/research/restmemory-c4), commit [724ad6d540561ebf7f5136f9fc1cbd7041fd6a07](https://github.com/slapshot/mORMot2/commit/724ad6d540561ebf7f5136f9fc1cbd7041fd6a07), figlio diretto C3. Una sola unit, ASCII CRLF conservato, verificata uguaglianza del contenuto riletto dal remoto.

Estratti tre metodi privati non virtuali: CaptureTrackedChanges (lock, cattura e pubblicazione snapshot), SendTrackedChanges (copia scrivibile, generazione, verifica esiti), CompleteTrackedChanges (finalizzazione sotto lock). TrackChangesAndFlush mantiene ammissione, gestione eccezioni/log e ownership del batch; da 197 a 64 righe, codice complessivo leggermente maggiore. I buffer gestiti rimangono nel chiamante tramite var; nessuna nuova API o campo. Ordine delete/add/update, scansioni, crescita array, lock, replay e ordine rilascio batch/finalizzazione conservati per costruzione. Equivalenza runtime, callback/rientranza, eccezioni e lifecycle da verificare.

## Prossimo gate

Pin storici completi in [versione inglese](2026-12-15-restmemory-c4-01-candidate.md). Labs `512f0f37d4a5366a96896b997746f9db0e14fe46`, FPC 3.2.5, SQLite dinamica 3.54.1 alt1; ricontrollare hash e source ID reali dell'host. Runner storico C3-R1 ed export edge supplementare ancora da individuare nell'evidenza privata. Il sorgente nativo e il build runner Labs sono disponibili al pin originale.

Recupero sorgenti C4-00 PASS; verifica ambiente e runner storico ancora aperta per la riproducibilità completa. C4-01 implementato ma non qualificato. Prima confronto C3/C4 con Lab 53E invariato: 11 probe per profilo, 299 asserzioni per profilo e variante, debug HeapTrc e release O2 separate; poi benchmark appaiati a 1k/10k/100k. Recuperare probe edge e qualificare lifecycle/rientranza e tutti i casi del piano prima di chiudere C4-01. Nessuna ottimizzazione C4-02 prima della review delle misure. Nessuna promessa di speedup.

L'operatore conferma la pubblicazione del post Synopse precedente; addendum con link preparato, pubblicazione non verificata indipendentemente. Nessun push upstream, merge dev/main o modifica prodotto.
