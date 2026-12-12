# R7D6 — Benchmark C1 con D condivisa (NON ESEGUITO)

[Protocollo inglese](2026-12-12-restmemory-01g-r7d6.md). Riprende R7D senza cambiare carico: ABD contro ABC1D, stessa D in entrambe, per isolare il costo C1. Due build release O2, 36 processi sequenziali, 1000/10000/100000 record, warmup e cinque coppie misurate per dimensione. Oracle SQL nativi, RSS/HWM e statistiche originali. Hash FPC/SQLite identici a R7D4. Nessuna soglia arbitraria, nessuna conclusione su disco o contesa. Eseguire dopo R7D5. Nessuna modifica framework.

## Runtime — 12 dicembre 2026, ore 13:44 — PASS

Archivio RESTMEMORY-01G-R7D6-20261212-134421-JaZsUKxG.tar.xz, SHA256 ricalcolato e corrispondente `9a633cbe431017503a734ccb144da7e2f137e551a4722181a269a8f067450c90`. Labs `152a4f9c3dc726a5da04e064de21a21fa2542a80`, ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`; FPC 3.2.5 e SQLite 3.54.1 alt1 con hash attesi. Ryzen 9 6900HX, 8 core/16 thread, governor powersave. Due build release O2 in 8 s wall, runtime sequenziale 5 s, exit 0. Tutti i 36 log e source ID verificati, 36 campioni riscontrati con i log, 30 misure e sei warmup, 15 righe statistiche ricalcolate. Tutti gli oracle SQL nativi superati. Nessun HeapTrc in questo benchmark.

Tempi in microsecondi, HWM in KiB; idle100 = 100 flush senza modifiche. La variazione è la mediana delle percentuali per coppia, non il rapporto delle mediane.

| Rows | Metric | ABD median | ABC1D median | Paired median % | ABD range | ABC1D range |
|---:|---|---:|---:|---:|---|---|
| 1000 | insert | 450 | 450 | 0.23 | 442–496 | 443–463 |
| 1000 | sparse | 43 | 43 | 0.00 | 42–48 | 42–46 |
| 1000 | dense | 695 | 693 | -0.44 | 687–707 | 683–737 |
| 1000 | idle100 | 206 | 226 | 9.71 | 202–223 | 223–233 |
| 1000 | peak KiB | 10344 | 10392 | 0.43 | 10328–10352 | 10320–10392 |
| 10000 | insert | 3200 | 3349 | 8.03 | 3100–3877 | 3283–4475 |
| 10000 | sparse | 170 | 168 | 8.88 | 140–211 | 158–190 |
| 10000 | dense | 6825 | 7018 | 4.73 | 6588–6891 | 6922–7623 |
| 10000 | idle100 | 2696 | 2701 | 0.26 | 2648–2736 | 2644–2738 |
| 10000 | peak KiB | 12652 | 13216 | 4.49 | 12556–12696 | 13200–13220 |
| 100000 | insert | 50434 | 52656 | 4.64 | 49658–51850 | 51786–53808 |
| 100000 | sparse | 2557 | 2922 | 13.46 | 2517–2596 | 2789–2967 |
| 100000 | dense | 77593 | 80793 | 3.46 | 77132–79604 | 79801–81700 |
| 100000 | idle100 | 44356 | 49261 | 11.06 | 42972–61722 | 47790–52353 |
| 100000 | peak KiB | 36192 | 41356 | 14.27 | 35984–36216 | 41252–41376 |

A 100k record: +2,22 ms circa per insert, +0,365 ms sparso, +3,20 ms massivo, +5,04 MiB di HWM mediano del processo. HWM non isola le allocazioni C1. Cinque coppie, una macchina, niente pinning CPU, disco, rete o contesa. Nessuna soglia prestazionale o decisione di adozione nel prodotto. Prima qualificazione restante, poi eventuale profiling.
