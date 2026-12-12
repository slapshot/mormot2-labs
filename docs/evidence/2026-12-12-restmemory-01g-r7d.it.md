# R7D — Benchmark comparativo flush ordinario (NON ESEGUITO)

[Protocollo inglese](2026-12-12-restmemory-01g-r7d.md).

A+B contro A+B+C1 esatti, build release O2 senza HeapTrc, SQLite reale in memoria e server normale. 1000/10000/100000 record, 1 warmup e 5 coppie misurate per dimensione, ordine alternato, processi isolati sequenziali (36 totali). Misure: flush insert iniziale, update 1%, update 100%, 100 flush puliti. Preparazione, verifiche SQL native e letture RSS fuori dal tempo. Identità e payload di tutte le righe, cardinalità, transazione chiusa verificati. Mediana, min/max, variazione percentuale mediana per coppia, RSS/HWM; HWM cumulativo processo, non sola cattura. Nessuna soglia arbitraria, nessun pinning CPU, hardware/governor registrati. Non misura disco, concorrenza o durabilità, nessun cambio framework. Da eseguire.
