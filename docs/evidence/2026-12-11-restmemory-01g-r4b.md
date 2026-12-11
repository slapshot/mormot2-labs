# RESTMEMORY-01G-R4B — extended Patch A regression

Verified archive SHA256: `628d8b0a7fd12830e8c88c25680f6593c428797635987607b739c82d6067f0a4`. Gate exit 0. Labs `fb812c66d95ee1db09f4292fd91cba2312ed6e84`, baseline `d3eb95d0cfcc80f25f6093781800564858f46117`, local candidate `ad3397bdd48e189eb127f9c6aff8e6cb40887eb8`. FPC 3.2.5, SQLite 3.54.1 alt1, library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`.

| Measurement | Original | Patch A | Total |
|---|---:|---:|---:|
| Native suites passed | 15/15 | 15/15 | 30/30 |
| Assertions passed | 499 | 499 | 998 |
| HeapTrc zero unfreed blocks | 15/15 | 15/15 | 30/30 |
| Sum of compiler-reported elapsed seconds | 136.1 | 140.6 | 276.7 |
| Sum of native suite elapsed seconds | 0.100152 | 0.098752 | 0.198904 |

All assertion counts match per suite. No detected regressions in selected ORM, transaction, persistence, cache, writer, batch, query, backup and RESTMemory suites. This is not the full upstream regression suite. The final deletion and retry problems remain separate.

The archive is from the sequential gate (no parallel phase timing or build-worker metadata). Compiler time represents approximately 99.93% of the sum of compiler and native suite times, excluding orchestration/process startup/packaging. The eight-worker candidate at e554027 parallelizes independent full builds per revision with isolated compiler cwd and unit/output paths; native suites remain sequential and verify each binary hash. No measured parallel speedup yet. Do not rerun an already qualified regression solely to measure speed unless needed; collect timing on the next appropriate gate. Do not share mutable compiled units across concurrent builds or reuse unverified binaries. Preserve isolation for timing/concurrency experiments.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3). Raw logs remain private. No upstream submission yet.

## Eight-worker follow-up — verified 2026-12-11

Archive SHA256 independently matched: `05e92a923bf16ed20306ac1a94d70d36f7c431ce27982dff1570454cca037b1f`. Same Labs, framework revisions, compiler and SQLite library hash as above. Provenance records build_jobs=8, runtime_jobs=1. Gate exit 0; all 30 suites PASS, 998/998 assertions, zero unfreed blocks in all 30 heap reports. All 30 full build logs present.

| Phase wall time (integer seconds, as recorded) | Original | Patch A | Total |
|---|---:|---:|---:|
| Parallel compilation | 25 | 24 | 49 |
| Sequential runtime and checks | 1 | 0 | 1 |

Sum of individual compiler-reported times in the parallel run: 356.7 s (overlapping, not wall time). Compared with the previous sequential sum of 276.7 s, the 49 s build phase gives an indicative 5.65x improvement and 82.3% reduction. This compares different timing definitions and single runs; it is not a controlled repeated speedup benchmark. No cache or shared mutable PPUs involved. Prefer eight workers for independent RESTMemory gate builds on this host; keep configurable and retain sequential timing-sensitive tests. Raw logs remain private.
