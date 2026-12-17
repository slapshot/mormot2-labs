# Lab 54 — MT01/MT02/MT03/I1 complete campaign

17 December 2026. Recorded campaign PASS (characterization for MT01, not concurrent assertion-counter correctness). Analysis archive SHA-256 df75dbf47ca66bedb23f4dc0f6454e804acceab7e47561c2278b300a5a4040ab; previous failure archive a519877b0cec93e690e39c165f6740b560bd97e49ae15bcf553a0ff3ca1a5c70. Both accompanying checksums and XZ integrity verified. Labs 0d618486b6cf9bed1a6041f34bf48b3da66555b7; official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, FPC 3.2.5 x86_64-linux, Ryzen 9 6900HX (8 cores/16 logical CPUs), amd-pstate-epp/powersave. No EP01 dependency.

Independent archive audit: 101 execution logs, 100 HeapTrc reports with matching allocated/freed block and byte counts and zero unfreed blocks, all per-run statuses PASS, exact NATIVE_RESULT counts except intentionally variable MT01 characterization. All 11 reported binary SHA-256 values match initial campaign, not independently recomputed (no executables supplied). 11 builds, cumulative 62525 ms. All expected records present in measured configurations.

## MT01: shared assertion counter

| Workers | Expected direct calls | Initial observed | Rerun observed | Rerun lost % |
|---:|---:|---:|---:|---:|
| 1 | 100000 | 100000 | 100000 | 0 |
| 2 | 600000 | 325219 | 311435 | 48.09 |
| 4 | 1200000 | 312664 | 310711 | 74.11 |
| 8 | 2400000 | 318292 | 443713 | 81.51 |
| Total | 4300000 | 1056175 | 1165859 | 72.887 |

Rerun lost 3134141 increments. Both campaigns combined: 8600000 intended direct calls, 2222034 counted, 6377966 lost (74.1624%); 18/18 multiworker trials reproduced loss, both single-worker controls exact. Both eight-worker aggregation controls completed 800000 iterations each with no worker Check calls. Rerun framework NATIVE_RESULT 1166089 includes 230 caller/bookkeeping assertions. Strict concurrent count correctness remains unsatisfied. No failing worker assertions injected. This is not evidence of false PASS on a failed assertion. Use per-worker results and caller assertions until negative worker/error contracts are qualified.

## MT02

OFF and ON each 15/15, zero failures, HeapTrc PASS. Default Run executes inline with OFF and on a background thread with ON. Explicit inline stays inline, forced background stays background. RunWait completed. The framework switch does not automatically parallelize published test methods. Repaired diagnostic parser accepted all modes; full campaign succeeded.

## MT03: native pool scaling

16 jobs x 4000000 iterations per measure. Three samples per configuration/profile, alternating order. 720/720 assertions per profile. All 36 diagnostic records verified, exact expected sum 1991982702 per job, distinct observed threads and peak active jobs equal requested pool size (one for serial). Timings exclude pool construction/destruction, include submission/execution/join.

| Workers | DEBUG us (three samples) | O2 us (three samples) | DEBUG median us | O2 median us | O2 speedup |
|---:|---|---|---:|---:|---:|
| serial | 99208,97430,95080 | 97689,94656,93940 | 97430 | 94656 | 1.00 |
| 1 | 97104,98262,94919 | 96065,101339,95723 | 97104 | 96065 | 0.99 |
| 2 | 51106,49882,49646 | 52112,50573,51336 | 49882 | 51336 | 1.84 |
| 4 | 27592,26519,26152 | 26820,25872,26472 | 26519 | 26472 | 3.58 |
| 8 | 17373,19326,13558 | 20364,14787,13266 | 17373 | 14787 | 6.40 |
| 16 | 12769,16212,13227 | 15850,12814,14675 | 13227 | 14675 | 6.45 |

O2 efficiency relative to serial and worker count: 98.53%, 92.19%, 89.39%, 80.02%, 40.31%. Eight workers are a reasonable starting configuration for this CPU workload, not a universal optimum; 8/16 median difference is small relative to spread. Only three samples per configuration; no statistical equivalence or causal attribution. Peak active jobs are not simultaneous CPU residency.

## I1: isolated process batches

Eight fixed prebuilt suites, 215 assertions per batch, 12 batches, 96 runs, 2580 assertion executions, all exact expected counts, zero failures and HeapTrc PASS. Verified diagnostic profiles for EP01 characterization suites and MT02 OFF. Fixed batches rather than work-conserving scheduler; no nested --multithread. Times include process/PTy/log/hash validation overhead, not build.

| Processes | Wall ms (three rounds) | Median ms | Speedup | Time reduction |
|---:|---|---:|---:|---:|
| 1 | 1400,1480,1469 | 1469 | 1.00 | 0% |
| 2 | 1005,1066,1062 | 1062 | 1.38 | 27.7% |
| 4 | 790,810,801 | 801 | 1.83 | 45.5% |
| 8 | 621,615,617 | 617 | 2.38 | 58.0% |

## Decision

MT01 reproducible finding; MT02 verified; MT03 and I1 measured in recorded scope. Favor isolated process-level suite parallelism and caller-side assertion aggregation; avoid nested oversubscription. Qualify worker failure accounting, exceptions, attribution, timeout/teardown and negative runner paths next, then HTTP/wire, SQLite, contracts/mutation and Python parity. No framework change, no Python removal, no general thread-safety claim or upstream submission. Raw archives remain private.
