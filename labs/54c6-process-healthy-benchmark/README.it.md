# Lab 54C6 — EP01-A6C benchmark del percorso sano

BENCHMARK_OBSERVED nello scope A/B registrato. [English](README.md). Stesse revisioni congelate bf51968f e cd41c08c, FPC 3.2.5 Linux x86_64, -O2 RTL, senza HeapTrc o fault injection.

Due workload: 5 byte per stream e 8 MiB per stream. Controllo esatto dei contenuti, exit code e assenza di buffer duplicati per ogni campione. Il tempo include avvio, trasporto, validazione callback, attesa e distruzione del processo: non misura isolatamente DoOutput. Dieci round appaiati alternando A/B e B/A, 10 processi piccoli e 2 grandi per variante per round (240 campioni), warmup esclusi. Conteggi callback, tempi grezzi, hash e metadati registrati. Una differenza mediana persistente superiore al 5% richiede indagine, non è un margine statistico di equivalenza. Nessuna conclusione prestazionale prima dei risultati.

Eseguire bash scripts/lab54-ep01-bench.sh <checkout-ufficiale> <checkout-candidato>. Archivio analisi e checksum nella home, evidenze complete sotto build/evidence/lab54. Nessuna modifica patch o prodotti.

[Report qualificazione](../../docs/evidence/lab54/ep01-a6c-healthy-benchmark/qualification.md): 240 campioni verificati, nessun rallentamento sistematico osservato nei due workload end-to-end.
