# C4-04A.2 — Data collection PASS; profiling NOT_QUALIFIED

16 December 2026. Archive RESTMEMORY-C4-04A2-Z95MWAjf.tar.xz, SHA-256 241c0b72c761015af003231a2276f1756cad850242aee19ab04dd58c9609f398 independently verified. Runner/analyzer SHA-256 match A2 plan. Replayed analyzer in separate copy: phase-samples.tsv, paired-overhead.tsv, overhead-summary.tsv, phase-summary.tsv, profile-verdict.txt all byte-identical. 39 native logs, 1,281 assertions with zero failures, 13 clean HeapTrc reports, 156 benchmark logs, 78 paired blocks (6 warm-up, 72 measured), 576 measured phase samples and 576 paired workload deltas. EXIT=0; profile verdict NOT_QUALIFIED: 4 within budget, 3 inconclusive, 17 outside.

## 100k observations (24 paired blocks)

| Workload | Paired median overhead % | 95% descriptive bootstrap interval % | Median scan+encoding share % | Median capture hold estimate us |
|---|---:|---|---:|---:|
| Insert | 0.22 | -0.25, 1.02 | 46.13 | 25848.5 |
| Dense | 5.65 | 4.88, 5.83 | 9.43 | 9075 |
| Sparse head | 4.65 | 2.28, 6.08 | 72.30 | 2270.5 |
| Sparse tail | 8.77 | 7.25, 12.43 | 55.50 | 1009 |
| Single first | 14.56 | 9.98, 22.44 | 97.59 | 2073 |
| Single middle | 20.13 | 18.00, 32.91 | 96.47 | 1166 |
| Single last | 24.41 | 21.49, 31.17 | 94.90 | 908 |
| Idle100 / last idle phase | 6.28 | 3.60, 9.80 | 100 | 227 |

Phase shares are medians of per-call ratios, from the instrumented build, not qualified baseline estimates. Add and Update include encoding. Last idle phase is one call, whereas external overhead compares 100 calls. Capture hold includes boundary costs. Dense BatchSend median share 87.36%, insert 49.37%. Expected-array resize median times 335.5 us insert, 158 us dense, 7/6 us sparse head/tail, 1/1/0 us single first/middle/last; nested inside other phases, not additive. Visits at 100k confirmed: 300001 first, 200001 middle, 100003 last, 100000 idle, 300001 sparse head, 102001 sparse tail. The pure scan counts are structurally known, but their measured timings remain subject to perturbation.

## Diagnostic limitations and next controlled experiment

A2 fixed CPU1, governor powersave; CPU frequency is sampled only before launching a process. Median prelaunch kHz at 100k differs markedly (clean 4457788, profile 2928231.5); this is a confounder, not proof of cause or actual in-phase frequency. Order-specific single-last paired median changes +24.41% clean-first and +24.74% profile-first. Clock calibration median 416 us per 10000 iterations with two clock calls and loop/check overhead at 100k. Direct clock cost alone appears unlikely to explain hundreds of microseconds of sparse differences; code generation/layout, frequency and workload/cache effects remain hypotheses.

Do not waive the budget or repeat the same A2 blindly. Proposed A2-R1 diagnostic: compare original clean, profile source with define disabled, full profile, and coarse profile (phase boundaries reduced, no nested resize timing). Inspect generated assembly for discovery/Add/Update/Clear and binary hashes, verify same flags and source pins. Record CPU topology/sibling and actual operating conditions; no silent governor or SMT changes. Consider optional perf stat on clean release, in a separate run if permissions permit, for cycles/instructions/cache/branch events; no reliance on hardware counters being available. Keep raw logs ANSI-free. Use fewer targeted paired blocks as diagnostic before full balanced requalification. Preserve baseline. No new algorithm, no upstream submission. C4-04B/C and C5 remain open.
