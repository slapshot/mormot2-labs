# RESTMEMORY-C4-02A — Results and review

**Status: completed; archive gate exit 0.** This is a C3/C4 characterization, not an optimization qualification.

## Provenance

- Archive: `RESTMEMORY-C4-02A-20261215-174359-Eb0aXK04.tar.xz`
- SHA-256: `05b756b8cad76a3c8a851664e8ccc33bab80911c73476f9ba5f21fe19365be66` (verified against the uploaded checksum file)
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`
- Labs: `39243222fb25c2fa785464f9932f0e8cae311d0b`
- FPC 3.2.5, RTL memory manager, dynamic SQLite source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`.
- Host: Ryzen 9 6900HX, 16 logical CPUs; CPU governor reported `performance`.

## Execution integrity

- 150 benchmark processes: C3/C4 × 1k/10k/100k × 25 runs.
- 24 measured matched pairs per cardinality, plus one warmup per variant/cardinality.
- All 150 logs contain exactly one `FLUSH_BENCH` and one `FLUSH_POSITION_BENCH` record and the pinned SQLite source ID.
- No missing or malformed sample; archive `gate-exit.txt` is `0`.
- Every measured phase ran exact SQLite row-count and payload predicates and checked that no transaction remained active.

## C4 vs C3 — paired median change at 100k rows

Negative means C4 was faster.

| Metric | Paired median change | Paired IQR | C4 slower pairs |
|---|---:|---:|---:|
| Insert | +0.493% | -0.412% to +1.096% | 16/24 |
| Sparse head 1% | -0.041% | -4.586% to +6.640% | 11/24 |
| Dense 100% | +1.173% | +0.760% to +2.039% | 20/24 |
| Single first | +3.512% | -5.577% to +16.023% | 15/24 |
| Single middle | -5.072% | -16.197% to +14.631% | 10/24 |
| Single last | -1.569% | -31.892% to +10.123% | 12/24 |
| Sparse tail 1% | -2.256% | -10.281% to +9.262% | 10/24 |
| 100 idle flushes | -0.583% | -10.397% to +7.790% | 11/24 |
| Peak RSS | -0.117% | -0.272% to +0.168% | 9/24 |

C4-01 is a structural extraction of capture/send/completion. It does not change traversal or lock boundaries. There is no broad performance gain. Dense 100k shows a small, directionally consistent C4 overhead in this run; keep it visible for later review rather than over-interpreting it.

## Methodological limitation

The first/middle/last phases always ran in that order, and sparse head always preceded sparse tail. Absolute differences between those phases are confounded by cache warming and phase order. They are descriptive only and do not establish that dirty position itself caused the difference.

Static source review provides a separate, valid optimization hypothesis: the clean prefix is found under `StorageLock`; the Add pass starts at `firstDirty`, but the partial-Update and clear passes restart at index zero. The prefix remains clean until the lock is released.

## Decision

C4-02A is complete. Do not infer a position speedup from its ordered phase timings. A small isolated candidate now reuses the already-proven clean prefix for the Update and clear loops. See [C4-02B candidate and qualification plan](2026-12-15-restmemory-c4-02b-prefix-reuse.md).
