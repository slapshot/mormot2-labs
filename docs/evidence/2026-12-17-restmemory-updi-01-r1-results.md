# UPDI-01-R1 — direct corrected upstream comparison (17 December 2026)

Status: DIAGNOSTIC_COMPLETE_NOT_QUALIFIED; exit 0. Archive RESTMEMORY-UPDI-01-AudMEIbf.tar.xz (33,924 bytes), SHA-256 e0bfd95f573e5f4bfd16cb0e7fdfcf1326c3652c06373f480754ea4b8a87415f independently matches supplied checksum. Raw archive to be retained in private restmemory-evidence by operator, not uploaded by this review.

Pins: original 80bfb37efa3dadca3d91ba789af220b55e46dc87; corrected upstream fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8; candidate 4b97ca8626a827270eab4a316d26e83ee6677240; lab 8b27b785c05d191f60803c64c5f59b5198ba77c3; archived runner 4af13913d28f9efe22c85974f2e0911aba0db351, blob 97dbf8ed19ab3fe94f3a578e7e22eccc9728c0d1, SHA-256 578d0c27632ab3df33916367a6c0ce80ba94ed229681c36aa0f37fdc3db6b6f3. The subsequent terminal-color-only runner change 3b9fcad9d88d976a3ad20d87efde6260bb69597b was not used for this run. No ANSI escape sequences in archived log files. The first run F1J8pTHH failed during Lab compilation (ambiguous FPC overload); test source only was corrected.

FPC 3.2.5, SQLite dynamic 3.54.1 alt1, RTL allocator, OpenSSL 4.1.1, Ryzen 9 6900HX, CPU2, amd-pstate-epp powersave unchanged. Provenance at 07:45:51, final benchmark launch 07:48:25 local (154 s; excludes final process/analysis/archive and earlier preflight). Official suite elapsed 1m17s.

## Correctness

10 native probes, 253 assertions, zero failures, 10 clean HeapTrc reports. Focused c5-index: 112 assertions including stable-ID fallback, configuration/legacy masks, best-effort failure, direct notification, concurrent next epoch, allocation fallback, capture reentry and wire equivalence. Three successful wire comparisons: 184, 1658 and 69 bytes. Crossover: 9 assertions. Both ordinary modes, engine masks, empty deletion and clean-tail tests passed. Official candidate headless default-disabled suite: 21 groups, 211,840,112 assertions, 0 failures, including StorageTrackChangesFailure (56 assertions). This is not a full official indexed-mode regression run.

All 20 fixed-mixed processes (4 warmup + 16 measured) have exact SQL oracle PASS and matching SQLite source ID. Independently checked all 80 C5_STATE lines: only indexed treatment enabled; 100 pending IDs and no fallback before sparse flush; zero pending after flush. All 28 diagnostic report rows independently reproduced from raw markers, including ranges and faster-pair counts. No formal noninferiority claim.

## Absolute median times (microseconds unless RSS)

| Metric | Old upstream | Corrected upstream | UPDI disabled | UPDI indexed |
|---|---:|---:|---:|---:|
| Seed add | 54636 | 61554 | 63300.5 | 63755.5 |
| Seed flush | 49823 | 33124 | 33025.5 | 33278 |
| Seed total | 104455.5 | 94632 | 96695.5 | 97034 |
| 100 idle flushes | 45218 | 47961.5 | 48040 | 9 |
| Fixed mutation | 84.5 | 90.5 | 94 | 143 |
| Fixed flush | 752 | 799 | 833.5 | 211 |
| Fixed total | 836 | 889.5 | 928.5 | 352.5 |
| Mixed flush | 1792 | 1894.5 | 1850 | 277.5 |
| Mixed total | 3795.5 | 3840.5 | 3845 | 2237.5 |
| Peak RSS KiB | 31060 | 31426 | 31520 | 31520 |

## Median paired percentage change against corrected upstream

| Metric | Disabled | Indexed |
|---|---:|---:|
| Seed add | +3.166 | +3.827 |
| Seed flush | -0.167 | +0.465 |
| Fixed mutation | +3.908 | +57.162 |
| Fixed flush | +5.848 | -72.582 |
| Fixed total | +5.671 | -59.576 |
| Mixed flush | -3.113 | -84.900 |
| Mixed total | -0.657 | -41.491 |
| Idle100 | +0.127 | -99.982 |
| Peak RSS | +0.216 | +0.299 |

Indexed fixed flush all 4 pairs faster, paired range -76.869% to -71.468%; fixed total all 4 faster, range -63.953% to -56.951%; mixed total all 4 faster, range -44.832% to -36.406%. Ratio of flush medians 3.787x, total 2.523x. Idle timing is only 8–9 us for 100 calls; do not generalize its ratio as an exact speedup. Disabled fixed flush range -12.639% to +17.446%, 2/4 faster; no zero-overhead claim. Corrected upstream seed flush -33.477% vs older upstream, seed add +12.232%; revisions differ in more than the BATCH fix, so no causal attribution to that fix alone.

## Disposition

Freeze prototype and evidence. Scope remains exact plain TRestStorageInMemory, no unique fields, documented synchronized stable-ID contract. Four measured pairs and one dataset are diagnostic only. C5-04 remains NOT_QUALIFIED; no merge or production adoption. Review any remaining source correctness/disabled overhead before changing code; optional focused 1M comparison subject to separate review/authorization (16 processes maximum, same runtime cap); no full matrix. Forum update can present measured results and restrictions as research, not a finished patch. No new source or benchmark changes here. Current runner defaults to build/evidence; archive manually after verification, then push private repository. Preserve checksums and failed attempts.
