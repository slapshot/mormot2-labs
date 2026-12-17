# UPDI-02 — final diagnostic and research disposition (2026-12-17)

Verdict: DIAGNOSTIC_COMPLETE_NOT_QUALIFIED; exit 0. Research closed for now, no further optimization campaign or merge recommended. The mutation-overhead target (ideally <=15% versus corrected upstream) was NOT met.

Archive RESTMEMORY-UPDI-02-Q8krs1a3.tar.xz (31504 bytes), verified SHA-256 8a0f8b063547d19a4d378a470b6dae0ca858a176f2d9a29551f84067e1f9bb65. Raw archive is for manual retention in the private evidence repository. Runner blob 7f8b3b80311fba09565d49d2f042f3689be382fe matches remote revision 3a5288b0363b640dd43516d26b169b4ee74dc97b. Runner SHA-256 3fb25ad4ca6b0596d334f38d885619df6c059e6ce41d31526ec9712045d3e69c. No ANSI escape sequences in archived logs. Framework: corrected fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8; UPDI-01 4b97ca8626a827270eab4a316d26e83ee6677240; UPDI-02 19f24d596f5e9facca78e68beee236c8e4720c1f. Lab 8b27b785c05d191f60803c64c5f59b5198ba77c3. One source unit +20/-2 compared with UPDI-01. Allocation/exception slow path extracted; capture-write check inline hint. No attribution of the effect to a single change without profiling.

## Verification

10 native probes, 253 assertions, zero failures, 10 zero-block/zero-byte HeapTrc reports. Three wire comparisons (184, 1658, 69 bytes). Official candidate default-disabled headless suite: 21 groups, 211852761 assertions, zero failures; FPC 3.2.5, SQLite dynamic 3.54.1 alt1, RTL MM, OpenSSL 4.1.1. All 20 SQL oracles and SQLite source IDs, 80 state markers, cyclic execution order, 20 sample rows and all 52 diagnostic rows independently checked/recalculated from logs. Four warmup processes, 16 measured, 4 paired blocks. Ryzen 9 6900HX CPU2, powersave unchanged. Recorded provenance 08:13:37; final launch 08:16:08 (151s, excludes last process and archive); official suite 1m18s. Numeric samples in [updi-02-samples.tsv](restmemory/updi-02-samples.tsv), original SHA-256 b30a7a36f3024c1987a16d71e2f63917f14fa11c6168a95bb30ec3558ca38ee2; Git blob 2cb0928ca36ea860f63b95a4e7e1c186cae6e077 (original blob 2cb0928ca36ea860f63b95a4e7e1c186cae6e077). Original diagnostic SHA-256 6e50da0980e8646110f38e1c13ed43a02ea746e931a41e13c54889f2669d3628.

## Results (100000 rows, 100 dirty, 16 add/delete churn)

| Metric | Corrected median | UPDI-01 indexed median | UPDI-02 disabled median | UPDI-02 indexed median | UPDI-02 indexed paired % vs corrected | UPDI-02 indexed paired % vs UPDI-01 |
|---|---:|---:|---:|---:|---:|---:|
| Seed add us | 66147 | 65466 | 62198 | 63694.5 | -4.694 | -2.943 |
| Seed flush us | 33416.5 | 33661 | 33427 | 33416.5 | +0.063 | +0.197 |
| Fixed mutation us | 93 | 155.5 | 100.5 | 139.5 | +50.060 | -7.157 |
| Fixed flush us | 829 | 271 | 820.5 | 206.5 | -76.206 | -22.497 |
| Fixed total us | 920 | 431 | 923.5 | 346 | -63.701 | -17.415 |
| Mixed total us | 3586 | 2166 | 3582 | 2179.5 | -40.438 | +0.819 |
| Idle100 us | 47777 | 8 | 47456.5 | 9 | -99.982 | +12.5 |
| RSS KiB | 31452 | 31520 | 31510 | 31508 | +0.178 | -0.038 |

UPDI-02 indexed mutation vs UPDI-01: all four faster, range -13.665% to -5.674%; versus upstream all four slower, range +32.381% to +67.021%. Fixed flush vs upstream all four faster, range -81.344% to -65.036%; fixed total all four faster, range -71.683% to -49.303%. Mixed total vs upstream all four faster, range -44.270% to -33.160%; vs UPDI-01 mixed essentially unchanged (range -8.122% to +4.883%). Disabled mutation +1.120%, fixed flush +2.559%, fixed total +2.108%, mixed total -0.730% versus corrected; no proof of noninferiority. Indexed mixed add +56.495% versus corrected. Peak RSS difference small. Idle 9us for 100 calls is near measurement granularity; no exact general speedup claim.

## Decision

The sparse workload benefit is demonstrated in the measured diagnostic, but the additional mutation latency remains material. Opt-in limited to exact plain TRestStorageInMemory without unique fields. Four measured pairs, one size and workload; official suite disabled only; no claim of general qualification. No production adoption, upstream-ready claim, full matrix, or 1M run. Keep both research branches, raw evidence and documented negative result. Forum follow-up can explain the experiment and limitations, thanking Arnaud for the accepted correctness fix. No automatic retries or recovery introduced; maintainer's send/result validation preserved. Stop spending development time on this optimization unless a concrete production requirement justifies reopening it.
