# RESTMEMORY-C4-02B — Qualified results

**Decision: PASS for the native tracking/flush candidate.** The framework candidate remains isolated; no merge, upstream submission or product integration was performed.

## Revisions and evidence

- Framework baseline: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07` (`research/restmemory-c4`).
- Framework candidate: `4057ba7ec219c60e0e183d0115647e35c4698cb1` (`research/restmemory-c4-02b`); exactly one commit ahead of baseline, changing only `src/orm/mormot.orm.storage.pas` (+5 lines, no deletions).
- Lab benchmark source: `05858a54e9f58eb3ce92b327a66bb7d2e0046190`.
- Qualification runner revision: `9372e557717b30d47290924a600aa537e2ed7dc5`.
- Full evidence archive: `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz`; SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`; gate exit `0`.
- Executed runner snapshot in the full archive: SHA-256 `efbc2fe9455161e261a874f8aa72f1636f36bb780e820b6298b0587a15732c43`.
- Sanitized audit bundle committed with this report: `RESTMEMORY-C4-02B-audit.tar.xz`; SHA-256 `d1a746c2d10efc2f09ed1dd08d906838e812c7d34d6f6471e86037211ed8f775`. It contains the executed runner snapshot, sanitized provenance, native results, all 150 benchmark samples, full summary TSV and gate exit marker.

## Environment and gate integrity

Omarchy Linux x86_64; AMD Ryzen 9 6900HX (16 logical CPUs); performance governor; FPC 3.2.5; RTL memory manager; dynamic SQLite 3.54.1, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Compiler, SQLite and static dependency hashes are preserved in the audit bundle.

- Exit 0; no STOP, ERROR or FAIL markers.
- 52 native probe executions (13 probes × baseline/candidate × debug/benchmark); 1,708/1,708 assertions passed.
- 26 debug HeapTrc reports: zero unfreed blocks.
- 150 benchmark processes: baseline/candidate × 1k/10k/100k × 25 repetitions.
- 24 matched measured pairs per cardinality plus one warmup per variant/cardinality (72 measured pairs total).
- Six balanced permutations of first/middle/last; sparse head/tail order alternated.
- All 150 sample logs contain the pinned SQLite source ID and one each of `FLUSH_BENCH`, `FLUSH_POSITION_BENCH` and `FLUSH_ORDER`. No sample missing or malformed. SQL oracles checked exact row cardinality and payloads and verified no active transaction after measured phases.

## Paired performance results

Percentages are paired median changes, candidate vs C4 baseline; negative means faster. IQR is the inclusive Q1–Q3 range of paired percentage changes. Times are microseconds; RSS is KiB. Full 27-metric summary and all samples are in the audit bundle.

| Rows | Metric | Baseline median | Candidate median | Paired median change | Paired IQR | Faster pairs |
|---:|---|---:|---:|---:|---:|---:|
| 1k | single middle | 13.00 | 12.00 | -8.013% | -15.575% to 0.000% | 16/24 |
| 1k | single last | 13.00 | 10.00 | -18.182% | -27.597% to -5.494% | 19/24 |
| 1k | sparse tail 1% | 33.00 | 32.00 | -8.333% | -21.250% to 0.000% | 17/24 |
| 10k | single middle | 60.00 | 77.00 | -21.820% | -29.042% to +6.189% | 16/24 |
| 10k | single last | 72.50 | 50.00 | -39.984% | -57.403% to -21.380% | 21/24 |
| 10k | sparse tail 1% | 172.00 | 132.50 | -21.251% | -31.556% to -7.418% | 19/24 |
| 100k | single first | 1,626.50 | 1,617.00 | -0.718% | -10.628% to +8.387% | 14/24 |
| 100k | single middle | 1,602.00 | 989.50 | -38.571% | -44.295% to -26.534% | 24/24 |
| 100k | single last | 1,634.50 | 746.00 | -53.392% | -58.560% to -46.688% | 24/24 |
| 100k | sparse tail 1% | 2,490.00 | 1,506.50 | -40.279% | -46.291% to -35.477% | 24/24 |
| 100k | dense 100% | 78,523.00 | 78,161.50 | -0.427% | -2.135% to +0.411% | 16/24 |
| 100k | insert | 53,202.50 | 52,985.00 | -0.254% | -1.202% to +1.571% | 12/24 |
| 100k | peak RSS | 41,000 | 41,054 | +0.029% | -0.156% to +0.449% | 10/24 |

## Interpretation

At 100k rows, middle, last and sparse-tail flushes improved in all 24 paired runs: 38.6%, 53.4% and 40.3% paired median respectively. At 10k, last and sparse-tail show the same direction; the 1k effect is smaller.

First-dirty, dense and insert are effectively neutral at 100k. Peak RSS is neutral at 100k (+0.029%). At 10k, peak RSS is +1.186% (160 KiB), higher in 23/24 pairs; this small size-specific difference is recorded. The 100k 100-idle-flush result is +4.303%, but its IQR spans -2.625% to +10.446%, so it is inconclusive and should be monitored rather than attributed to the pointer change.

## Decision and boundary

C4-02B meets the native correctness and paired performance acceptance criteria for this tracking/flush optimization. The candidate remains on its isolated framework branch. No merge into the baseline, push to `synopse/mORMot2`, pull request or product integration was performed. Broader persistence durability, crash recovery, concurrent lifecycle and product integration remain separate work.
