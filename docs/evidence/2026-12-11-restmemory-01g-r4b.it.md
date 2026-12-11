# RESTMEMORY-01G-R4B — Regressione estesa Patch A

[Provenienza, checksum e dati completi](./2026-12-11-restmemory-01g-r4b.md).

Archivio verificato, exit 0. 30/30 suite, 998/998 asserzioni (499 per variante), zero blocchi non liberati in tutte le esecuzioni. Nessuna regressione nelle suite selezionate, non equivale alla suite ufficiale completa.

Tempi sommati dai log: compilazione 276,7 s; runtime nativo 198,904 ms. Il 99,93% della somma riguarda la compilazione, esclusi overhead. Archivio del gate sequenziale; accelerazione a 8 worker non ancora misurata. La versione e554027 parallelizza le compilazioni indipendenti, mantenendo directory separate e test nativi sequenziali con verifica checksum. Nessuna condivisione di unità compilate mutabili. Non ripetere una regressione già qualificata soltanto per misurare lo speedup; raccogliere i tempi al prossimo gate appropriato. Conservare l'isolamento delle prove prestazionali e concorrenti.

Cancellazione finale e retry rimangono problemi aperti. Nessun invio upstream.
