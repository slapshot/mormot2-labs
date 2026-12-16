# C5-01 — first indexed candidate: exploratory PASS (10k/100k)

16 December 2026. Archive RESTMEMORY-C5-01-2ZV5DVZU.tar.xz SHA-256 37aa0e60975a84f164924e31c2ba9390f4b35890c9be931b1c54afd5872dd538 independently matched supplied checksum. Runner, analyzer and selection source hashes match documented pins. EXIT=0. 54 native probe logs: 1,708 prior plus 114 C5-specific assertions (57 release + 57 debug), 1,822 total, zero failed; 16 HeapTrc reports zero unfreed blocks. 84 benchmark logs (42 realistic and 42 fixed/mixed), all SQL oracles passed. Isolated replay of archived analyzer reproduced observations.tsv, paired-deltas.tsv, summary.tsv, peak-rss.tsv, index-states.tsv byte-for-byte. 1,584 metric observations and matched contrasts each, 264 summary groups, 36 RSS records, 576 state records. Same FPC/SQLite pinned toolchain, CPU2/core1/sibling3, powersave, fixed affinity. Framework f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7, Lab 4012476f50f53d9c4a67425a41066dbfcba9f93c.

## 100k flush (paired median percentage change, six blocks)

| Distribution | Dirty % | C5 indexed vs C4-02B | C5 indexed vs same executable disabled (where shown) |
|---|---:|---:|---:|
| Random | 0.1 | -88.22 | -88.73 |
| Random | 1 | -60.83 | -59.72 |
| Random | 10 | -4.83 | |
| Random | 50 | -1.62 | |
| Clustered | 0.1 | -93.76 | -92.74 |
| Clustered | 1 | -61.27 | -64.53 |
| Clustered | 10 | -12.95 | |
| Clustered | 50 | -4.20 | |
| Alternating | 0.1 | -89.09 | -88.13 |
| Alternating | 1 | -57.95 | -57.29 |
| Alternating | 10 | -11.16 | |
| Alternating | 50 | -2.62 | |

All six pairs favor indexed for each of the six sparse scenarios against both controls. At 100k 0.1%, absolute flush medians us baseline/indexed: random 2279/266.5; clustered 2198.5/136.5; alternating 2511.5/274.5. Combined mutation+flush paired deltas respectively -82.08%, -88.27%, -83.78%. At 1% combined deltas -43.95%, -42.20%, -41.84%. At 10k 10% combined deltas +5.52%, +3.06%, +4.71% (random, clustered, alternating). At 10k 50% +2.25%, +1.01%, +3.37%. At 100k 50% combined -1.01%, -0.49%, -1.99%. These are descriptive and not equivalence results. Dense fallback state verified.

## Fixed-K and mixed cost

| Metric (absolute median us) | 10k baseline | 10k indexed | 100k baseline | 100k indexed |
|---|---:|---:|---:|---:|
| 100 idle calls | 1496.5 | 14 | 30364 | 15 |
| 100 fixed Retrieve+Update | 55.5 | 66.5 | 88 | 140 |
| Fixed flush | 180.5 | 139.5 | 1211 | 266.5 |
| Fixed mutation+flush (independently summed per block) | 238 | 207 | 1299.5 | 405.5 |
| Mixed flush | 200.5 | 170 | 2354.5 | 259.5 |
| Mixed total | 291 | 267.5 | 4340.5 | 2178.5 |
| Mixed deletes | 30 | 32 | 1782.5 | 1791 |

100k paired median deltas: fixed mutation +61.32%, fixed flush -77.82%, fixed combined -68.67%, mixed flush -87.64%, mixed total -47.37%, idle100 -99.95%. Mixed total and fixed flush faster in all six pairs at both cardinalities. Same executable disabled->indexed: 100k fixed mutation +59.30%, fixed combined -62.42%, mixed total -48.84%, idle100 -99.95%. Idle median of aggregate 100 calls, 15us is near timer resolution per call; ratio of medians ~2024x at 100k not an exact single-call acceleration. At fixed K, indexed flush medians rise 139.5->266.5 us with N x10; baseline 180.5->1211 us. Not proof of independence from N. 100k RSS medians KiB baseline 37418, disabled 37274, indexed 37302; 10k 13258,13092,13090. Whole process, not isolated index memory.

## Decision and limitations

C5-01 feasibility demonstrated for tested workloads; no final qualification or upstream claim. Keep candidate unchanged for next 1M run using same runner a6f4bbd4514790932e497c0e12e82fc254068c78 and RESTMEMORY_LARGE=1. It is an integrated candidate comparison, not another baseline-only campaign. Next focus: validate exact scan/index serialized payload/order (including callbacks and ID reuse), complete mutation-path audit, OOM/fallback, default disabled overhead and opt-in contract, then pre-register performance and memory budgets for final qualification. Fixed update overhead and small-table dense combined regressions need investigation; no tuning threshold from one exploratory matrix alone. Existing direct-mask restrictions and unsupported source mutation during capture callbacks remain. A2 profiling NOT_QUALIFIED unchanged. No merge/tag or product integration. Archive raw evidence retained locally.
