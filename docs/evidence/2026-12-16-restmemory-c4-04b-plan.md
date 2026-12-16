# C4-04B — Realistic dirty distributions

Status: candidate published; Pascal compilation and real execution NOT RUN. 16 December 2026.

## Fixed inputs
- Official 80bfb37efa3dadca3d91ba789af220b55e46dc87 (C1-specific Lab probes disabled).
- C4-01 724ad6d540561ebf7f5136f9fc1cbd7041fd6a07 and C4-02B 4057ba7ec219c60e0e183d0115647e35c4698cb1. No framework edits, no profiling define.
- Lab 53E 0f1af10a1ea81e422b0b31226bca12774e68b5ef, main blob 5f402c6586c18cbfb31c5a3da700c0dae0954eb9. Existing modes preserved.
- FPC 3.2.5 / RTL / dynamic SQLite 3.54.1 alt1 / pinned compiler, library and static dependency hashes as A2.
- Runner cb3bf2371f9159d3faae38ad18ddc4e509333945, blob 78d14cead28afa78ec049acf14dec41192fc77aa, SHA-256 b23169824d6d1e2b58ddfc47304df3ac7fe29d457cbcbcc321ecaf95336d91f8.
- Analyzer d4938bb8a637e7f5d4e50f1d0d1f1c014ac45b9e, blob 65850b37e43e5fc3fc60f0d4ff47e1e29811ef23, SHA-256 8ba5890e7216b34532cfc67f59d2562e8372d557e83077cf81f819eff84b15af.

## Workloads and verification
Three distributions: deterministic pseudo-random partial Fisher-Yates (32-bit LCG modulo bounded range; not a claim of statistically uniform sampling), four nonoverlapping contiguous clusters in equal quarters, and rotated evenly spaced IDs (literal alternating at 50%). Four dirty densities 0.1%, 1%, 10%, 50%. Seeds and scenarios generate identical ordered unique ID lists across variants. Each process seeds one in-memory source and SQLite destination and cycles through 12 scenarios; expected state persists across scenarios. Timed sections are public ORM Retrieve+Update loop and separate TrackChangesAndFlush call. Seed, ID selection, SQL oracle and final clean flush excluded from timed sections. Oracle maintains an independent expected-state temporary SQL table using bounded 256-ID statements and verifies exact cardinality, all row IDs, labels and values after every scenario; same ID list as mutation generator, independently replayed in Python with rolling 32-bit digest. Not a cryptographic proof or independent PRNG implementation of selection semantics. The oracle itself can affect cache and memory state outside timed windows; same protocol for all variants. Peak RSS includes the fixture, oracle and ID arrays, not solely framework allocations.

Default 10k and 100k: one warm-up three-way block and twelve measured blocks per size, all six variant permutations twice, each scenario at every within-process position once. Variant order and scenario rotation marginally balanced, not fully crossed. 78 benchmark processes, 72 measured; 864 workload observations, 1,728 paired contrasts (three comparisons, two metrics), 144 summary groups. Four builds (three release plus C4-02B debug), 39 existing C1+ native probes, 1,281 expected assertions, 13 debug HeapTrc reports plus one additional debug realistic-oracle heap check. Official uses realistic SQL oracle, not C1-only regression suite. A2 NOT_QUALIFIED remains unchanged; no new identical-binary negative control in this matrix.

Separate opt-in RESTMEMORY_LARGE=1: 1M only; 21 benchmark processes, 18 measured, six measured three-way blocks, 216 workload observations, 432 paired contrasts. Exploratory, only half the scenario rotations. Require >=6 GiB MemAvailable and >=5 GiB finite cgroup v2 headroom where visible, per-process 4 GiB virtual address limit, timeout. These are conservative safeguards, not proof against external memory pressure or all cgroup configurations. Run after normal matrix is reviewed.

Pin logical CPU away from core 0 if topology permits; RESTMEMORY_CPU override. Record topology, governor, load, memory and prelaunch frequency; no changes to governor/SMT, no perf claims. Median paired deltas, IQR and faster/slower counts are descriptive, not p99 or definitive performance qualification. No fixed speed threshold; exact correctness gate. Theoretical visit counts for C4-02B use first dirty ID and contiguous original seed order; not measured visit counters. ANSI only terminal, raw logs unchanged.

## Local checks
Reconstructed exact published runner and analyzer bytes in container and verified Git blob hashes. bash -n, all four embedded Python blocks compile, analyzer py_compile. Synthetic default 78-process log matrix (not benchmark evidence) produced 864 observations, 1,728 paired contrasts, 144 summary rows and 72 RSS rows; corrupted digest rejected. All twelve 1M selections checked for bounds and uniqueness at one seed. Actual Pascal compiler unavailable in container; SQL fixture integration and all real measurements await workstation. No merge or baseline modification.
