# RESTMEMORY-UPSTREAM-01C-FULL-R1C — PASS

14 dicembre 2026 · [Evidenza inglese e pin](2026-12-14-restmemory-upstream-01c-full-r1c.md).

Riutilizzati entrambi i binari FULL-R1B, con hash invariati e copia fisica in percorsi corti. Quattro bind/listen AF_UNIX superati (51–67 byte). Scomparsi i cinque fallimenti per variante di Multi thread process. Nessuna ricompilazione o modifica sorgenti.

Official 211.808.360 asserzioni, C3 211.720.444, zero fallimenti su entrambe, exit 0. Totale 423.528.804; checksum e somma dei 21 gruppi per variante verificati. ORM Core 1.371.747, SQLite Memory 1.600.877, Insert Failure 15, Storage Track Changes 50 e QuickJS 40.840 su entrambe. Unix domain sockets 69.692/69.690; Multi thread process 628.596/628.607. Le differenze di conteggio non sono fallimenti né benchmark.

Suite headless FPC 3.2.5, O3, x64mm server, SQLite dinamica 3.54.1 alt1, --nontp --fullthreads. Oracle saltato, DuckDB server senza asserzioni, UI e credenziali DB esterni assenti. Restano Labs estesi, Debian e review lifecycle/rientranza. Nessun claim di copertura universale o assenza di leak.

Congelare C3; paper e post devono descrivere tentativi sperimentali e conoscenza ancora in approfondimento degli internals mORMot2, senza svalutare le competenze generali dello sviluppatore. Refactoring solo dopo pubblicazione forum.
