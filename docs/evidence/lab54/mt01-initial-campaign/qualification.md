# Lab 54 MT campaign — initial run, 17 December 2026

PARTIAL_EXECUTION / MT01_CHARACTERIZED / MT02_OFF_PASS / HARNESS_ERROR.
Analysis of operator-supplied failure archive. SHA-256 a519877b0cec93e690e39c165f6740b560bd97e49ae15bcf553a0ff3ca1a5c70; accompanying checksum and XZ integrity verified. Labs 6ffeb1d8eeae38613a8c0810fb12146cf1098127, official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, FPC 3.2.5 x86_64-linux, 16 logical CPUs, amd-pstate-epp/powersave. No EP01 patch dependency. Eleven successful builds (10 debug, one optimized), cumulative measured build time 62152 ms. Executable hashes are reported, not independently recomputed from binaries.

## MT01: concurrent shared assertion counter

All 11 diagnostic records present. Single-worker control exact; all nine multiworker direct probes lost increments. Eight-worker caller aggregation completed 800000 iterations with zero direct worker Check calls. All independent local iteration counts and arithmetic results passed.

| Workers | Direct Check calls expected | Observed | Lost | Lost percent |
|---:|---:|---:|---:|---:|
| 1 (one trial) | 100000 | 100000 | 0 | 0 |
| 2 (three trials) | 600000 | 325219 | 274781 | 45.80 |
| 4 (three trials) | 1200000 | 312664 | 887336 | 73.95 |
| 8 (three trials) | 2400000 | 318292 | 2081708 | 86.74 |
| Total | 4300000 | 1056175 | 3243825 | 75.44 |

The suite reported 1056405 assertions including 230 caller/bookkeeping assertions, failed=0 cases_failed=0, 31 ms internal elapsed time, HeapTrc zero unfreed blocks and balanced allocation/free counts. Binary SHA-256 afab158206c455651e6c8aec74ba0232d28403019852db71829d5310b36ce46b. Characterization mode (strict=0) accepts observed positive lost increments; PASS is not certification of counter correctness. No failing worker assertions were injected, so this evidence does not establish failure-counter accuracy or error propagation. Observations are consistent with non-atomic inc(fAssertions) in TSynTestCase.Check at the tested revision. Avoid shared concurrent Check in migrated tests; aggregate per-worker results and check on caller pending further qualification. No upstream change proposed.

## MT02 OFF and harness interruption

All three methods passed, 15/15, zero failures, HeapTrc zero, 962 us internal suite time. Default and explicit inline ran on caller, forced mode on another thread. Binary SHA-256 78eafe6a2ba54a025cc1f11fecdf6e1d1e9877a49146e0c14065c1d9042d8dc9. The framework progress notification and two MT02_RESULT markers share physical lines, so the campaign's anchored grep counted only one of three records. The per-probe status is PASS, overall campaign FAIL exit=1. This is a harness error, not a Pascal test failure.

The corrected gate matches the exact multiset of three mode markers regardless of progress prefix. Replayed against the supplied log and synthetic missing/duplicate variants: correct accepted, both negative cases rejected. No Pascal source changes. The corrected full campaign remains NOT_RUN. MT02 ON, MT03 debug/optimized and I1 have no runtime evidence yet. Do not claim a pool or suite speedup.

Raw archive remains private. Next rerun the corrected campaign, then qualify worker failure/exception attribution and negative runner paths before bulk Python replacement. No Python tests removed.

## Harness repair follow-up (17 December 2026)

Independent readback of aaa1bdee6f25f5a20f724a2af0c27a2eac9c8782 found that the published shell script contained a duplicated campaign tail and a broken MT02 expected-mode assignment. The commit diff and raw source independently confirm the corruption. The original script was restored from 6ffeb1d8eeae38613a8c0810fb12146cf1098127 with only the MT02 gate replaced; see fa5c126bf24bfdbb9bfb1433681fda28228328ce. Expected modes are generated with printf rather than ANSI-C quoting. Isolated Bash gate syntax and six synthetic fixtures were executed: prefixed valid markers accepted; missing, duplicate, wrong, empty and suffixed mode records rejected. Remote full-script readback matched the intended source exactly; complete script bash -n and full native campaign remain pending operator execution. No new runtime evidence archive was available for this review. All previously reported Pascal results are historical; MT02 ON, MT03 and I1 remain NOT_RUN in available evidence. No framework or Pascal source changes, no Python removal.
