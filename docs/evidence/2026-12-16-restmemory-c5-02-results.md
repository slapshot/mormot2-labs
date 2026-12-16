# C5-02 — bounded crossover exploratory PASS (100k/1M)

16 December 2026. Archive RESTMEMORY-C5-02-RJ0nmftg.tar.xz SHA-256 59f5eaf66769519425908373b041a6ad1c456dae7aa54d076a609f4debfdee45 matched supplied checksum. Runner, analyzer and selection SHA-256 match candidate protocol. EXIT=0. Independently counted 70 native logs, 2462 assertions (2135 existing + 309 augmented C5-index + 18 crossover), zero failures and failed cases, 17 zero-unfreed HeapTrc reports. 84 timing processes (42 realistic and 42 fixed/mixed) plus two debug oracle workloads, all passed. Replay of archived analyzer in separate copy regenerated observations.tsv, paired-deltas.tsv, summary.tsv, peak-rss.tsv and index-states.tsv byte-identically. 2232 observations and contrasts each, 372 summary groups, 36 RSS records, 792 index-state records. Pins BASE 4057ba7ec219c60e0e183d0115647e35c4698cb1, LEGACY f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7, C5 abcc2ff89d44ec73b667c38a8cb06ad65ee0e552, LAB 7a3439a74d8641a33bc0e151b490bdb64d6bc912. CPU2/core1/sibling3, powersave, pinned FPC/SQLite.

## Predeclared exploratory screen
38/38 scalar checks passed (24 sparse flush/combined, six dense combined, four random10% 1M baseline/legacy, two fixed/mixed and two RSS). This is descriptive screening, not final statistical qualification or a runner exit criterion.

## Paired median flush deltas C5-02 vs C4-02B (%)
| N | Pattern | 0.1% | 1% | 2.5% | 5% | 10% | 50% |
|---:|---|---:|---:|---:|---:|---:|---:|
|100k|Random|-89.25|-56.50|-38.27|-22.75|-0.88|-0.87|
|100k|Clustered|-92.73|-69.21|-42.68|-25.06|-0.22|+0.02|
|100k|Alternating|-89.04|-58.00|-43.44|-25.24|+1.05|-4.07|
|1M|Random|-89.51|-44.89|+2.27|+3.06|-1.05|+1.00|
|1M|Clustered|-96.58|-68.46|+1.25|-0.13|-0.25|-1.17|
|1M|Alternating|-89.69|-52.50|+1.10|+0.96|+0.67|-2.04|

1M random 10% absolute median flush us baseline/legacy/bounded 127208.5/164472.5/126276. Paired bounded vs legacy flush -21.02% (6/6 faster), combined -13.04% (6/6); vs baseline -1.05% and -0.52%. C5-01 vs baseline +28.40% in same matrix. Conservative cap has real opportunity cost: 1M clustered 2.5% C5-01 -43.06% vs baseline, bounded +1.25%; bounded vs legacy +67.64%. At 1M 2.5% all distributions lose prior indexed gains; 5% also loses clustered/alternating gains. Do not claim optimal crossover.

1M fixed mutation median 144.5/162 us (+15.17% paired), fixed flush 27300.5/534.5 us (-98.01%), mixed flush 27970.5/515 us (-98.15%), mixed total 49783.5/22527.5 us (-54.74%), idle100 820626.5/15.5 us (-99.99811%, near per-call resolution). 100k fixed mutation +73.78%, fixed flush -74.31%, mixed total -48.22%. RSS whole-process median KiB 100k baseline/legacy/bounded 36786/37296/37146, paired bounded -0.65%; 1M 272370/273230/265712, paired bounded -2.44%. RSS includes fixture and SQL oracle, not isolated index cost.

## Exact payload checks
C5-01 release, C5-02 release/debug each verified scan/index retained snapshot equality for mixed sparse (184 bytes), dense fallback (1658 bytes) and delete-only (69 bytes). Nine matching comparisons; explicit replay and SQL oracle passed. Crossover boundary tests passed release/debug. Not exhaustive.

## Next
Preserve C5-02 as conservative candidate; no further threshold sweeps required before correctness audit. Keep C5-01 comparison reference. Complete mutation-path audit (including unique-field replacement, direct masks, loading, callbacks, deletion/reinsertion), fault injection of allocation failure, default-mode compatibility, additional deterministic differential tests and native official suite. Decide opt-in API contract explicitly; no production/upstream qualification yet. Investigate mutation cost with focused tests only where it informs decisions. Pre-register final independent confirmatory campaign, including 10k/100k/1M, disabled control, sparse/mixed/dense, memory and sufficient samples for tail estimates if needed. No merges/tags/Heartbeat integration. A2 profiling remains NOT_QUALIFIED; no hardware perf evidence. Consolidate research narrative and links rather than reproducing raw logs.
