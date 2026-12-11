# RESTMEMORY-01G-R4B — Regressione estesa Patch A

[Provenienza, checksum e dati completi](./2026-12-11-restmemory-01g-r4b.md).

Archivio verificato, exit 0. 30/30 suite, 998/998 asserzioni (499 per variante), zero blocchi non liberati in tutte le esecuzioni. Nessuna regressione nelle suite selezionate, non equivale alla suite ufficiale completa.

Tempi sommati dai log: compilazione 276,7 s; runtime nativo 198,904 ms. Il 99,93% della somma riguarda la compilazione, esclusi overhead. Archivio del gate sequenziale; accelerazione a 8 worker non ancora misurata. La versione e554027 parallelizza le compilazioni indipendenti, mantenendo directory separate e test nativi sequenziali con verifica checksum. Nessuna condivisione di unità compilate mutabili. Non ripetere una regressione già qualificata soltanto per misurare lo speedup; raccogliere i tempi al prossimo gate appropriato. Conservare l'isolamento delle prove prestazionali e concorrenti.

Cancellazione finale e retry rimangono problemi aperti. Nessun invio upstream.

## Controprova a otto worker — verificata 11 dicembre 2026

SHA256 archivio verificato: `05e92a923bf16ed20306ac1a94d70d36f7c431ce27982dff1570454cca037b1f`. Stesse revisioni, FPC e hash SQLite. build_jobs=8, runtime_jobs=1. Exit 0, 30/30 suite, 998/998 asserzioni e zero blocchi non liberati in tutti i 30 heap trace. Presenti tutti i 30 log di build integrale.

Wall time compilazione: 25 s originale + 24 s patch = 49 s; runtime e controlli 1 s + 0 s, risoluzione intera. Somma tempi individuali compilatore parallelo 356,7 s (sovrapposti, non wall time). Confronto indicativo con la somma sequenziale 276,7 s: 5,65x, riduzione 82,3%. Non è un benchmark controllato a ripetizioni e le metriche temporali differiscono. Nessuna cache o PPU mutabile condivisa. Preferire otto worker configurabili per build indipendenti RESTMemory su questo host; runtime sensibili ai tempi isolati.
