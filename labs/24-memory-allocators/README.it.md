# Lab 24 — Carichi memoria

Allocazioni/refill e lifetime oggetti bounded; test nativi di checksum e conteggi. Benchmark: `raw 1024 4` o `objects 1024 64`. Allocatori alternativi da qualificare separatamente.

Build: `bash scripts/build-labs.sh 24-memory-allocators`. Status: candidate, NOT RUN in this repository.

[English](README.md)

## Approfondimento

[MM-REQUAL-01](REQUALIFICATION.md) — recupero pianificato della matrice storica degli allocatori, ownership cross-thread e churn prolungato, a partire dalla nuova baseline HTTP dei Lab 15/16. Nuovo gate non eseguito.
