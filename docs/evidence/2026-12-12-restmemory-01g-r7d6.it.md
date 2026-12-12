# R7D6 — Benchmark C1 con D condivisa (NON ESEGUITO)

[Protocollo inglese](2026-12-12-restmemory-01g-r7d6.md). Riprende R7D senza cambiare carico: ABD contro ABC1D, stessa D in entrambe, per isolare il costo C1. Due build release O2, 36 processi sequenziali, 1000/10000/100000 record, warmup e cinque coppie misurate per dimensione. Oracle SQL nativi, RSS/HWM e statistiche originali. Hash FPC/SQLite identici a R7D4. Nessuna soglia arbitraria, nessuna conclusione su disco o contesa. Eseguire dopo R7D5. Nessuna modifica framework.
