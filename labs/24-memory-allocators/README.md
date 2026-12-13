# Lab 24 — Memory workloads

Raw allocation/refill and bounded object lifetimes; native checks compare checksums and allocation counts. Benchmark CLI: `raw 1024 4` or `objects 1024 64`. Alternate allocator profiles require separate qualification.

Build: `bash scripts/build-labs.sh 24-memory-allocators`. Status: candidate, NOT RUN in this repository.

[Italiano](README.it.md)

## Follow-up

[MM-REQUAL-01](REQUALIFICATION.md) — planned recovery of the historical allocator matrix, cross-thread ownership and long-lived allocation churn, based on the newly qualified Lab 15/16 HTTP baseline. No execution claim for the new gate.
