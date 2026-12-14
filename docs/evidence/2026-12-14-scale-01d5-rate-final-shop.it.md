# SCALE-01D5 — Esito rate offerto standalone (Omarchy negozio)

Esecuzione 14/12/2026 08:39:20Z. Branch `feature/lab-scale-01-02`, commit labs `7a149fcce790d401e176b4ea5e74d0c23f1df5f5`; mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; FPC 3.2.5; Python 3.14.10; kernel `7.3.6-17-omarchy`; SQLite dinamica 3.54.1 alt1, Source ID `555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Profilo `rate-final`, RTL, TRWLightLock, RESIDENT 1M Zipf1, DURABLE deferred/POLL, pool4, 64 connessioni, coda client 256, budget 25ms pre-invio. Una build RTL 4,9s, 56 warning/81 note; nessuna modifica Pascal e nessuna ripetizione dei gate storici.

Archivio `SCALE-01D5-rate-final-20261214T083920Z-6yq8f4vd.tar.xz`, 3.041.992 byte. SHA256 ricalcolato indipendentemente e coincidente: `dd20f9f96e8c0816cd56536c8a03b49ca6566277d9ed8ca79774a75fc876f496`.

## Esito: NESSUN RATE LOCALE QUALIFICATO

La rampa ha selezionato 2.000 req/s (misurazione PASS). La prima ripetizione è fallita; il runner ha quindi provato una sola volta il fallback a 1.000 req/s. Anche questo ha fallito la prima ripetizione. Nessuna ulteriore ripetizione e nessun soak. `d5_selected_rate=null`; stato `NO LOCAL RATE QUALIFIED / capacity NOT QUALIFIED`.

| Fase | Offerte | 302 corretti | Corretti/s | p95 ms | p99 ms | Drop client pre-invio | Gate |
|---|---:|---:|---:|---:|---:|---:|---|
| 2k warm rampa | 10.000 | 9.816 | 1.963,2 | 8,0 | 18,5 | 184 scaduti | FAIL |
| 2k rampa | 20.000 | 20.000 | 2.000 | 8,1 | 23,0 | 0 | PASS |
| 4k warm rampa | 20.000 | 13.446 | 2.689,2 | 49,7 | 58,4 | 6.423 scaduti + 131 coda | FAIL |
| 4k rampa | 40.000 | 32.085 | 3.208,5 | 45,5 | 53,9 | 7.915 scaduti | FAIL |
| 2k warm repeat | 10.000 | 9.532 | 1.906,4 | 23,2 | 40,4 | 212 coda + 256 scaduti | FAIL |
| 2k repeat 1 | 40.000 | 39.936 | 1.996,8 | 8,0 | 8,7 | 64 scaduti | FAIL |
| 1k warm fallback | 5.000 | 5.000 | 1.000 | 36,8 | 47,2 | 0 | FAIL |
| 1k fallback repeat 1 | 20.000 | 19.532 | 976,6 | 38,0 | 60,6 | 189 coda + 279 scaduti | FAIL |

Il gate richiede tutti i 302 corretti, zero drop client pre-invio, nessuna incertezza/errori di campionamento, p95<=10,5ms, p99<=25ms, backlog stabile e drain. La ripetizione 2k rispetta le soglie di latenza sui completati, ma 64 richieste su 40.000 sono scadute nella coda client: il gate end-to-end rigoroso fallisce. Anche il fallback 1k mostra latenza elevata e 468 drop client. Non sono 503 né errori di trasporto del server. Generatore e server condividono host, CPU/scheduler e storage: questa prova non separa le cause. A 4k i 64 worker client risultano occupati, coda client picco 256, click pending 128 e deferred pending 64. Nessuna causa storage è dimostrata.

## Verifica indipendente della persistenza

L'archivio contiene entrambi i database e i sidecar WAL/SHM. I controlli Python SQLite read-only restituiscono `PRAGMA integrity_check = ok` per entrambi. Catalogo: 1.000.000 righe canoniche, attive e non scadute. Click DB: 149.347 righe, sequenza continua 1..149.347, click_journal vuoto. Gli otto TSV delle fasi contengono complessivamente 149.347 ID unici; ogni ID corrisponde al payload esatto nel DB (normalizzazione del rank numerico TSV in `l<rank>`). Nessun duplicato, ID mancante/extra o payload errato. Contatori finali: deferred_accepted/attempt_302/click_accepted/click_committed/click_durable_seq/click_wait_confirmed tutti 149.347; 503, rifiuti, unconfirmed, failure, timeout, pending ed errori tutti zero. Nessuna perdita di evento ACK osservata in questa prova.

Massimi contatori cumulativi: wait 486,793ms; append 141,580ms; apply 453,388ms; click queue 128; deferred 64; batch 64. Non sono misure isolate di fsync. VmHWM 258.668 KiB (~252,6 MiB), PSS 254.813 KiB (~248,8 MiB).

## Decisione

D4B resta completato; RW resta solo il finalista dello screening, Critical resta default in assenza di prove più forti. D5 **non ha qualificato capacità sostenibile** né a 2k né a 1k. Una singola rampa a 2k è passata e i percentili della ripetizione 2k sui completati sono buoni, ma non sono rispettati zero-drop e ripetibilità. Nessun soak eseguito. Non pubblicare 2k o 1k come capacità sostenibile.

Prossimo lavoro: niente ripetizione D4B né dei gate native storici. Usare generatore separato/host isolato e mantenere contabilizzazione intended-start e ACK rigorosi; diagnosticare prima scadenze della coda client e variabilità della latenza. WAL/FULL invariato, nessun allentamento del gate e nessun cambio dei default produttivi. Qualifica completa 3x60s + soak 600s e host isolato/remoto ancora aperti; SCALE-02 è fase successiva distinta.
