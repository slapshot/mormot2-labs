# R7D — Benchmark comparativo flush ordinario (NON ESEGUITO)

[Protocollo inglese](2026-12-12-restmemory-01g-r7d.md).

A+B contro A+B+C1 esatti, build release O2 senza HeapTrc, SQLite reale in memoria e server normale. 1000/10000/100000 record, 1 warmup e 5 coppie misurate per dimensione, ordine alternato, processi isolati sequenziali (36 totali). Misure: flush insert iniziale, update 1%, update 100%, 100 flush puliti. Preparazione, verifiche SQL native e letture RSS fuori dal tempo. Identità e payload di tutte le righe, cardinalità, transazione chiusa verificati. Mediana, min/max, variazione percentuale mediana per coppia, RSS/HWM; HWM cumulativo processo, non sola cattura. Nessuna soglia arbitraria, nessun pinning CPU, hardware/governor registrati. Non misura disco, concorrenza o durabilità, nessun cambio framework. Da eseguire.

## Primo tentativo runtime — 12 dicembre 2026 — FAIL

SHA256 verificato `f0ae2e01a7e5a5bbd1766a3a0ce19e43387b2035cb14f4afa4499abec08e00f3`. Labs `5e5c73ff3083598105ee467a98ba4c675e372049`, AB 37b28c0a, ABC1 09a97573; FPC 3.2.5, SQLite 3.54.1 alt1 e hash atteso. Due build release riuscite, 7,8/7,7 s compilatore, wall 7 s interi. Ryzen 9 6900HX, governor powersave. Exit 1: tentato soltanto AB/1000/0. Insert e oracle SQL riusciti, flush sparso restituisce False. Nessun risultato FLUSH_BENCH, nessun samples.tsv/summary.tsv, candidato non eseguito. Nessuna conclusione prestazionale o attribuzione di un nuovo bug. Causa non ancora nota. R7D1 aggiunge diagnostica per fase, log nativo e osservazione separata del batch, senza cambiare carico o framework.
