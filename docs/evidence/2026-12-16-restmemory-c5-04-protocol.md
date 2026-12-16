# C5-04 · Independent confirmatory protocol

16 December 2026. **Pre-registered, NOT RUN.** Reject partial matrices. Run only after all [C5-03](2026-12-16-restmemory-c5-03-contract.md) native, SQL, HeapTrc, fault and official gates pass on the same sources. Preserve all failed attempts. Changing the candidate, input, criteria or sample size requires a new dated protocol before collecting replacement data.

**R1 amendment (16 December 2026, before any C5-04 timing data):** the first correctness gate stopped after the debug hardening suite with ten unfreed blocks / 320 bytes and a teardown access violation, despite 4,566 passing assertions. The final framework pin is replaced by `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`, a fault-injection-only fix to use the FPC RTL-managed out-of-memory exception instead of manually allocating EOutOfMemory. Prior pin `0f57b240577eeb09f1487cef8277b51cad663c8d` remains immutable. No production code, treatment, budget, sample count or analyzer change; correctness must be rerun and pass first. See [R1 evidence](2026-12-16-restmemory-c5-03-r1.md).

## Inputs and order

| Treatment | Commit in slapshot/mORMot2 | Index |
|---|---|---|
| baseline, C4-02B | 4057ba7ec219c60e0e183d0115647e35c4698cb1 | unavailable |
| legacy, C5-01 | f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7 | on |
| bounded, C5-02 | abcc2ff89d44ec73b667c38a8cb06ad65ee0e552 | on |
| disabled, C5-03 | ceb984d9114fe0e8931b49f7ce7d32d8497b179f | off |
| indexed, C5-03 | ceb984d9114fe0e8931b49f7ce7d32d8497b179f | on, same executable |

Lab cfe442bca48a695571a8f29734ca2ce75be3622e. Each benchmark build uses identical source, FPC 3.2.5 -O2, dynamic SQLite 3.54.1 alt1, RTL, no profiler, fault or hardening defines. The C5 interface define is absent only for C4. Run sequentially on Omarchy Ryzen 9 6900HX, CPU2, physical core 1. Record affinity, topology, SMT, frequency policy, environment, pins and binary hashes. Do not adjust power policy or SMT. The 1M stress case exceeds the upstream intended in-memory size. Check actual memory and cgroup headroom before running it.

Use 10k, 100k and 1M. Each size has one excluded warm-up block then 40 matched blocks. Each treatment starts two fresh processes per block. In total 1,230 processes, 1,200 measured. Each ten-block cycle consists of the five cyclic relabelings of (0,1,4,2,3) and their reversals, permuted by a fixed digest. Each treatment occupies each position eight times, each ordered adjacent pair occurs eight times. The 18 scenario rotations occur two or three times apiece. Swap fixed/realistic process order by block. Use new seeds spaced 32 apart, with the same seed and scenario order across treatments in a block. No optional stopping, reranking, outlier removal or historical timing data. The block is the sampling unit. Repeated fixed work and operations within a process are not independent replicates.

## Required observations

Recompute all 18 selections and digests, including warm-ups. Verify pending registrations and fallback at every density, lifecycle markers, positive times, both process peaks, exact source ID and SQL oracle termination. Index states are collected outside measured regions. Collect mutation, flush and their sum for random, clustered and alternating distributions at 1, 10, 25, 50, 100 and 500 per thousand. Also collect fixed K=100 mutation, flush and sum, idle100 aggregate, initial Add and flush and their end-to-end time, mixed update/add/delete/flush phases and end-to-end time, and two Linux process VmHWM values in KiB including fixtures and SQL. Mixed uses 100 updates and 16 additions and deletions. The sums exclude instrumentation gaps. Only the two explicitly timed end-to-end intervals include orchestration. Report medians, paired percentage changes, IQR, extrema, wins and all ten pairwise contrasts. All five TSV reports must replay byte-identically.

## Acceptance fixed before data

All 68 measurements per size for disabled and indexed are primary versus C4-02B. For each pair let the signed margin be candidate minus (reference times percentage / 100 plus allowance). Negative is favorable. All percentages below are fractions of reference expressed as percentages. First matching row wins.

| Endpoint | 10k | 100k | 1M | Additive allowance |
|---|---:|---:|---:|---:|
| Either mode, each peak RSS | 105% | 105% | 105% | 512 KiB |
| Disabled, every time | 105% | 105% | 105% | 5 µs |
| Indexed idle100 | 10% | 10% | 10% | 0 |
| Fixed flush | 85% | 50% | 10% | 0 |
| Fixed mutation + flush | 95% | 65% | 20% | 0 |
| Mixed end-to-end | 95% | 75% | 75% | 0 |
| Each distribution mutation, fixed mutation, mixed update and mixed add | 120% | 120% | 120% | 100 µs |
| 0.1% each distribution, flush / combined | 80 / 90% | 40 / 60% | 40 / 60% | 0 |
| 1% each distribution, flush / combined | 90 / 95% | 75 / 85% | 75 / 85% | 0 |
| All other times, including intermediate and dense flush and combined, seed, mixed delete and mixed flush | 105% | 105% | 105% | 5 µs |

For every one of 408 endpoints require a strictly negative 32nd smallest margin of 40 and negative median margin in both chronological halves. Treat ties as non-wins. The one-sided binomial tail for at least 32 successes under p=0.5 is 0.000091083. The union bound over 408 is below 0.038 assuming independent blocks with stable sign probabilities. No independence of endpoints is needed. This is a conservative engineering decision, conditional on that sampling assumption. It gives no universal power guarantee. Check time-order and environment logs for drift and autocorrelation before interpreting it statistically. A failure is NOT_QUALIFIED, including insufficient precision. Reference comparisons with C5-01/C5-02 explain trade-offs only. An isolated mutation allowance recognizes the previously observed fixed overhead and cannot offset a combined failure. Do not claim p99, equivalence, hardware-counter attribution, durability, upstream compatibility or production readiness.

Analyzer SHA-256 020a5dabd0f8b62079ec53682fc23d2a31be682529b4488f09cb04ac9ca76189. Selection helper frozen at blob f0efb5d276d3f842179c5e60b7f5cd20d3c9ac5d. Expected measured rows are 40,800 observations, 81,600 paired differences, 2,040 summaries and 408 decisions. The state table includes warm-ups and has 24,600 rows.
