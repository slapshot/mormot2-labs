# R7D3 — Isolamento unione set dirty e inline (NON ESEGUITO)

[Protocollo inglese](2026-12-12-restmemory-01g-r7d3.md). Due varianti indipendenti da AB: union sostituisce il cast con b^ := b^ + Fields lasciando inline; noinline rimuove soltanto inline conservando il cast. Ipotesi sul parametro const set, non prova di bug compilatore. Sei build O1/O2 senza gh/g/gl, 18 esecuzioni, 576 asserzioni attese se tutte completate. Test precedenti più 12 controlli diretti di unione/idempotenza TrackChangeUpdated e UpdateOne senza parsing JSON. PASS richiede esecuzioni valide, riproduzione baseline e tutti i test union superati; noinline diagnostico. Diff e commit solo locali, niente cambio C1 o Heartbeat. Restano minimizzazione, analisi assembly, integrazione, leak, benchmark e regressione. Da eseguire.

## Risultato runtime — 12 dicembre 2026 — FAIL (ipotesi respinte)

SHA256 verificato `3683d484ba66f191f9b2ee283a067472038d5d487a210063e0e9887391f7bf52`. Labs `31067d721aa922d25dc0f6c60cefe78eeecfd23e`, AB 37b28c0a, union fde00c88, noinline 7468a7a2; diff indipendenti verificati. FPC 3.2.5, SQLite 3.54.1 alt1, source ID conforme in 18 esecuzioni. Sei build parallele 8 s wall, exit 1, invalid=0, senza HeapTrc. Tutte le varianti: benchmark falliti; maschere O1 73/84, O2 72/84; tracking diretto 12/12 per ogni profilo. 507/576, 69 fallimenti, tracking diretto 72/72. D1/D2 inefficaci e scartate.

Il vero override TRestStorageInMemory.EngineUpdate usa modified senza inizializzarlo nel ramo senza campi univoci: FillFrom(SentData) non riceve @modified. Il ramo unique lo passa già. La correzione candidata D passa @modified anche nel ramo ordinario. Conferma runtime R7D4 da eseguire. Nessuna attribuzione a FPC.
