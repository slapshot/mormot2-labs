# C5-01 — 1M exploratory PASS, crossover regression identified

16 December 2026. Archive RESTMEMORY-C5-01-y3lnrRe0.tar.xz SHA-256 178a13f84bbe3384306f1f0f8e1b4ace604ddc36608633b00b6da4ce853b4613 matches supplied checksum. Runner, analyzer, selection hashes match previous candidate. EXIT=0; 54 native logs, 1,822 assertions zero failed, 16 zero-unfreed HeapTrc logs, 42 benchmark processes (21 realistic, 21 fixed/mixed) all SQL oracle PASS. Replay in isolated directory returned 0 and regenerated all five TSVs byte-identically; unrelated Python environment warmup warning on stderr. 792 observations and paired contrasts each, 132 summary groups, 18 RSS records, 288 state records. Pins BASE 4057ba7ec219c60e0e183d0115647e35c4698cb1, C5 f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7, LAB 4012476f50f53d9c4a67425a41066dbfcba9f93c; same toolchain, CPU2/core1/sibling3, powersave.

## Paired median flush change (%) vs C4-02B, 6 blocks

| Distribution | 0.1% | 1% | 10% | 50% |
|---|---:|---:|---:|---:|
| Random | -90.09 | -53.97 | +28.87 | +1.02 |
| Clustered | -96.55 | -71.51 | -4.02 | +0.39 |
| Alternating | -89.91 | -53.76 | -3.96 | -0.52 |

All 36 sparse 0.1/1% pairs faster. Combined Retrieve+Update and flush paired deltas at 0.1%: random -85.70%, clustered -92.50%, alternating -86.03%; at 1%: -42.78%, -55.94%, -44.40%. Random 10% flush regression +28.87% (IQR +26.89..+30.67, 6/6 slower), combined +16.53%; same binary disabled->indexed flush +29.64%, combined +18.33%. The 10% workload takes indexed path; 50% scan fallback confirmed. Hypotheses include ID lookup locality, sorting and scattered accesses; phase attribution not measured. At 50% combined +1.48..+2.82%. Baseline->disabled realistic flush medians -2.44..+1.30%, descriptive only.

## Fixed-K/mixed, medians in us

| Metric | Baseline | Indexed | Paired delta % |
|---|---:|---:|---:|
| 100 idle calls | 817659 | 16 | -99.99804 |
| 100 Retrieve+Update | 144.5 | 162 | +12.75 |
| Fixed flush | 27285 | 498 | -98.19 |
| Fixed mutation+flush (sum per block, independently calculated) | 27429 | 658 | -97.62 |
| Mixed flush | 27484 | 518 | -98.11 |
| Mixed delete | 20454 | 19886 | -3.04 |
| Mixed total | 48512 | 20604.5 | -57.90 |

All six fixed/mixed flush and total pairs faster. Absolute fixed flush medians 10k/100k/1M baseline 180.5/1211/27285 us vs indexed 139.5/266.5/498 us. Not evidence of strict independence from N. Idle aggregate 16us near single-call clock resolution; ratio of medians is not a precise per-call speedup. Whole-process peak RSS medians KiB baseline 272380, disabled 272208, indexed 280414; ratio of medians +2.95%, paired median +0.31%, not an isolated index allocation measurement.

## Decision

Freeze C5-01 as exploratory reference (no tag or merge). Main opportunity now: crossover policy, since random at 10% shows material regression on large N; test conservative lower threshold or bounded registration count against C5-01 and C4-02B, not another unchanged baseline campaign. Do not select final threshold using these six blocks alone; evaluate intermediate densities and fixed-K workloads. Separate correctness work: differential wire payload/order, complete mutation-path audit, OOM/fallback, capture callback contract and default-mode compatibility. Pre-register final performance/memory budgets before confirmatory campaign. Opt-in only, not production/upstream-qualified. A2 profiling remains NOT_QUALIFIED; no hardware counter attribution.
