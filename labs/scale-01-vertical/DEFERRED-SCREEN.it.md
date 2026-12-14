# SCALE-01D3D — Spike risposta DURABLE differita

Stato: CANDIDATO / NON ESEGUITO. [Contratto completo e fonti upstream](DEFERRED-SCREEN.md).

Il pin mORMot2 espone AsyncHandle, HTTP_ASYNCRESPONSE e AsyncResponse; nessuna modifica al framework. Il nuovo dispatcher bounded copia handle, server borrowed, seq, target e deadline, non conserva Ctxt. Un solo thread di risposta, distinto dal writer SQLite; ammissione e enqueue sotto gate, pending include in-flight. Nessun lock dispatcher durante attesa/invio. ACK 302 solo dopo watermark confermato, 503 senza header ACK in caso di rifiuto o esito incerto. Nessun retry su handle (identifica la connessione, non il singolo exchange); ritorno AsyncResponse è un tentativo, non prova di consegna. Click ammesso non cancellato al disconnect. Shutdown: chiude ammissioni dispatcher, join mentre server e writer sono vivi, poi libera listener e proprietari. Default blocking invariato.

`python3 scripts/qualify-scale-01.py --profile deferred-screen --client-threads 2`

Gate breve: DEBUG/RTL, suite native, wave DEBUG con HeapTrc live, keep-alive e client chiuso senza lettura; due finestre crash RTL prima/dopo ACK, con probe pool1/capacity1 per dimostrare disponibilità /health e rifiuto bounded prima della conferma. Due celle di confronto blocking/deferred a pool4, RTL DURABLE, 64 connessioni, poll, critical, 50k l1, 5s warmup/10s misura. Solo 30s nominali di carico; niente ripetizione campagne precedenti o SERVER. Nessuna qualifica capacità o adozione produttiva; restano da qualificare lifecycle/cancellazione e shutdown sotto guasti/carichi più ampi. Archivi SCALE-01D3D-deferred-screen-* in build/evidence.


Eseguito: [evidenza verificata](../../docs/evidence/2026-12-14-scale-01d3d.it.md). PASS spike locale, capacità non qualificata. Deferred finalista D4, blocking default.
