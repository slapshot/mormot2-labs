# RESTMEMORY-UPSTREAM-01C-C2-R1B — verified PASS

14 December 2026 · [Italian summary](2026-12-14-restmemory-upstream-01c-c2-r1b.it.md) · [Earlier C1 technical note](2026-12-14-restmemory-upstream-01c-technical-note.md).

C2 is an experimental optimization of C1, not an upstream API or production endorsement. The first R1 attempt failed preflight because a historical extracted manifest was missing; R1B pinned hashes directly. No C2 correctness failure occurred in R1. The archived R1B patch changes only the expected-result allocation in TrackChangesAndFlush: reserve the known deletions, grow geometrically with a maximum bound for actual add/update entries, trim to captured count before snapshot publication. The send, resolution and locking sequence is unchanged.

**Observed:** exit 0; 598/598 native assertions, 22/22 debug/release test executions, 11/11 debug HeapTrc reports with zero unfreed blocks; 171 benchmark processes. Archive checksum, all native summaries and 171 benchmark logs were independently rechecked; all 15 reported aggregate rows matched independent recalculation. 18 measured triples + one warmup triple at each of 1k/10k/100k; all six permutations of the three variants occur three times. Same FPC 3.2.5 RTL, O2, SQLite 3.54.1 alt1 in-memory workload, native exact SQL oracles. All prior limitations apply.

| Resident rows | Metric | Official median | C1 median | C2 median | C2 vs C1 paired % | C2 vs official paired % |
|---:|---|---:|---:|---:|---:|---:|
| 1,000 | Insert (µs) | 488 | 489 | 493.5 | +0.099 | +1.547 |
| 1,000 | Sparse (µs) | 45 | 46.5 | 51 | +4.548 | +4.444 |
| 1,000 | Dense (µs) | 710 | 707 | 721.5 | +2.727 | +0.286 |
| 1,000 | Idle100 (µs) | 205 | 229 | 208.5 | −7.573 | +1.471 |
| 1,000 | HWM (KiB) | 10364 | 10544 | 10384 | −1.536 | +0.193 |
| 10,000 | Insert (µs) | 3255.5 | 3538.5 | 3590 | +0.207 | +10.556 |
| 10,000 | Sparse (µs) | 160.5 | 166 | 161 | −0.312 | +10.031 |
| 10,000 | Dense (µs) | 6985.5 | 6877.5 | 7015.5 | +1.312 | −0.295 |
| 10,000 | Idle100 (µs) | 2663.5 | 2768 | 2722 | −1.049 | +1.898 |
| 10,000 | HWM (KiB) | 12676 | 13348 | 13180 | −1.152 | +3.964 |
| 100,000 | Insert (µs) | 50201.5 | 54042.5 | 54085 | +0.080 | +7.508 |
| 100,000 | Sparse (µs) | 2532.5 | 3121 | 2906.5 | −4.805 | +15.063 |
| 100,000 | Dense (µs) | 77725 | 78795.5 | 78988.5 | −0.004 | +1.341 |
| 100,000 | Idle100 (µs) | 45036.5 | 53135 | 48751.5 | −9.938 | +2.058 |
| 100,000 | HWM (KiB) | 36162 | 41216 | 40476 | −1.800 | +11.919 |

Paired percentages are medians of repetition-wise ratios, not ratios of absolute medians. At 100k the C2-vs-C1 paired IQR was insert [-2.549,+2.525]%, sparse [-11.507,-2.384]%, dense [-1.693,+1.775]%, idle [-17.579,-2.958]%, and HWM [-2.015,-1.492]%. Gains in sparse/idle/peak RSS are not universal at all sizes. HWM is process peak RSS, not allocator accounting. No disk durability, concurrency performance or SLA claim. No pooling with earlier R4B results.

## Reproducibility

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C1 (local): `0b6e475c8411e7528cd336cc32c22faa8b68553d`
- C2 (local, direct C1 child): `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`
- Executed Labs: `512f0f37d4a5366a96896b997746f9db0e14fe46`
- Archive SHA-256: `85c44b3de343d24f01d883502ba5e71a7531efc57249de9a6d36bd1e620c208e`
- C2 storage unit SHA-256: `b0423d626b1f6682f0b553ead17ffcbe4333a920e551e6af4782159afa94f5f8`
- C2 release binary SHA-256: `43361e26ebbe555cdfa86c0fe39745f8a273f215309011e138319f64e256bc69`

## Next: C3 and framework qualification

C3 is a proposed single change to the capture path: when no deletions are pending, discover the first dirty record under the capture lock before allocating TRestBatch; return success if entirely clean; reuse the index for the Add pass only, retaining the full Update pass and capture/clear ordering. The batch constructor moves under the capture lock. Callback reentrancy/custom engine and lock behavior remain open review items; no runtime C3 result yet. C3-R1 runner is locally prepared, Bash/Python and transformation checked on the function reconstructed from archived C1/C2 diffs; benchmark aggregation checked using duplicated control logs, not measured C3 results. Planned 598 existing assertions + 21 edge assertions on each of C2/C3, 300 processes (24 measured four-way permutations + warmup at each size). Preserve all reference binaries; one new candidate framework worktree, isolated source export for edge tests, no product changes. Full upstream test/mormot2tests.dpr suite on official and selected candidate using a common documented local profile; record optional/missing external services and baseline failures separately. Independent official A/B/D regression, lifecycle review, scale/tail performance, cross-host Debian and extended Labs remain open. Update paper with same-session charts only after actual C3 evidence. Raw logs remain private.
