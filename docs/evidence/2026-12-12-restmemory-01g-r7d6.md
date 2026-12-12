# R7D6 — paired C1 benchmark with shared D fix (NOT RUN)

Resume original R7D protocol without changing workload: exact ABD 276b2de765ceab2963494304eb76318c7d8dd7a0 versus ABC1D 150a8b5d70bb199751e053aa021cc53fc5fb8c2d. D is shared, so the intended framework difference is C1, not the previously broken dirty mask. Two release O2 builds, no debug instrumentation, five measured pairs and one warmup for each of 1000/10000/100000 rows. 36 fresh sequential processes, alternating order; native exact SQL oracles outside timed intervals, same RSS/HWM and median/range/paired change calculations. Parser accepts historical AB/ABC1 or new ABD/ABC1D labels. FPC and SQLite hashes match R7D4. No performance threshold, no disk durability or contention claim. Run after R7D5 qualification. No framework change.

## Runtime — 2026-12-12 13:44 +01:00 — PASS

Archive RESTMEMORY-01G-R7D6-20261212-134421-JaZsUKxG.tar.xz, SHA256 independently recomputed and matched `9a633cbe431017503a734ccb144da7e2f137e551a4722181a269a8f067450c90`. Labs `152a4f9c3dc726a5da04e064de21a21fa2542a80`; ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`; FPC 3.2.5 and SQLite 3.54.1 alt1 binary hashes match R7D5. Linux 7.3.6-17-omarchy, Ryzen 9 6900HX, 8 cores/16 threads, powersave governor. Two release builds wall 8 s, sequential runtime wall 5 s, exit 0. All 36 processes and source IDs checked, all 36 measurement records matched their original logs, 30 measured runs and six warmups. All 15 summary rows independently recomputed from samples (medians and paired relative changes). All native workload guards and SQL oracles passed. No HeapTrc in this benchmark.

Times are microseconds except peak process HWM in KiB; idle100 measures 100 clean flushes. Paired change is median of individual paired percentage changes, not ratio of medians.

| Rows | Metric | ABD median | ABC1D median | Paired median % | ABD range | ABC1D range |
|---:|---|---:|---:|---:|---|---|
| 1000 | insert | 450 | 450 | 0.23 | 442–496 | 443–463 |
| 1000 | sparse | 43 | 43 | 0.00 | 42–48 | 42–46 |
| 1000 | dense | 695 | 693 | -0.44 | 687–707 | 683–737 |
| 1000 | idle100 | 206 | 226 | 9.71 | 202–223 | 223–233 |
| 1000 | peak KiB | 10344 | 10392 | 0.43 | 10328–10352 | 10320–10392 |
| 10000 | insert | 3200 | 3349 | 8.03 | 3100–3877 | 3283–4475 |
| 10000 | sparse | 170 | 168 | 8.88 | 140–211 | 158–190 |
| 10000 | dense | 6825 | 7018 | 4.73 | 6588–6891 | 6922–7623 |
| 10000 | idle100 | 2696 | 2701 | 0.26 | 2648–2736 | 2644–2738 |
| 10000 | peak KiB | 12652 | 13216 | 4.49 | 12556–12696 | 13200–13220 |
| 100000 | insert | 50434 | 52656 | 4.64 | 49658–51850 | 51786–53808 |
| 100000 | sparse | 2557 | 2922 | 13.46 | 2517–2596 | 2789–2967 |
| 100000 | dense | 77593 | 80793 | 3.46 | 77132–79604 | 79801–81700 |
| 100000 | idle100 | 44356 | 49261 | 11.06 | 42972–61722 | 47790–52353 |
| 100000 | peak KiB | 36192 | 41356 | 14.27 | 35984–36216 | 41252–41376 |

At 100k rows C1 adds about 2.22 ms median initial flush, 0.365 ms sparse flush, 3.20 ms dense flush and 5.04 MiB median process HWM. HWM is cumulative process memory including source, destination and allocator, not isolated capture storage. Small sample size, no CPU pinning, one machine, no disk/network or contention. Do not extrapolate to production throughput. No performance threshold or product adoption decision. Optimize only after remaining correctness gates and profiling.
