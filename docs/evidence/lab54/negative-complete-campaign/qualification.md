# Lab 54 — MT04 / MT05 / 54F negative campaign
17 December 2026. Recorded 28/28 scenario observations, 27/27 HeapTrc gates, one expected external watchdog exit 124 (no HeapTrc claim on forced termination). Campaign PASS is successful characterization, not proof of correct framework error propagation. Archive SHA-256 a5d25b50762d17f624cc04cccfa085365c56d133ec502811114c947fe11b0a36; XZ and accompanying checksum verified. All 28 run statuses, exit codes, NATIVE_RESULT rows where applicable, all 27 HeapTrc allocation/free block and byte counts and zero unfreed blocks independently checked against archive logs. Labs 1d8552cb9d5735a52e9ac8b406729c97a96b5976; official mORMot2 bf51968f4862d197727495dcf264783830fbb0d8, FPC 3.2.5 x86_64-linux, DEBUG/RTL. Three successful builds, cumulative 17825 ms; binaries not supplied for independent hash recomputation.

## MT04 — Concurrent failed assertions
12 runs, each intentionally exits 1. All expected unique failure IDs present; no missing or duplicated entries.
| Workers | Direct Check calls | Counted (excluding two runner checks per trial) | Failed calls injected / recorded |
|---:|---:|---:|---:|
| 1 | 3000 | 3000 | 12 / 12 |
| 2 | 6000 | 6000 | 24 / 24 |
| 4 | 12000 | 11548 | 48 / 48 |
| 8 | 24000 | 21315 | 96 / 96 |
| Total | 45000 | 41863 | 180 / 180 |

The shared total counter loses 3137 increments in this workload, but all 180 failure entries and failure-counter increments are accounted for. All 180 entries have empty TestName. The 1-worker case is a pool worker, not inline. Results qualify only these workloads, not arbitrary failure rates or thread safety.

## MT05 — Worker exception and attribution
| Mode | Exit | Assertions | Failed | Entries | TestName |
|---|---:|---:|---:|---:|---|
| inline-raise | 1 | 0 | 0 | 1 | Worker error |
| forced-raise | 0 | 1 | 0 | 0 | absent |
| pool-raise | 0 | 2 | 0 | 0 | absent |
| forced-caught | 1 | 2 | 1 | 1 | Worker error |
| pool-caught | 1 | 3 | 1 | 1 | Worker error |
| forced-check | 1 | 2 | 1 | 1 | empty |
| pool-check | 1 | 3 | 1 | 1 | empty |

Each reached=1/finalized=1. Both unhandled background exception scenarios report All tests passed successfully, exit 0 and zero failure entries: reproducible stimulus with observed unreported exceptions in two distinct execution paths (one run each). This is not a claim that mORMot2 promises automatic exception propagation or that exceptions are absent from all internal logging. Direct worker Check(false) produces a recorded failure with missing method attribution in both cases. Catching the exception in the worker and reporting via caller-side Check gives a failing result and correct attribution. Prefer explicit per-worker error result + join + caller assertions, not shared concurrent Check or reliance on automatic exception reporting.

## 54F — Negative runner
| Mode | Exit | Assertions | Failed | Entries | Setup/body/methodcleanup/cleanup |
|---|---:|---:|---:|---:|---|
| positive | 0 | 1 | 0 | 0 | 1/1/1/2 |
| false | 1 | 1 | 1 | 1 | 1/1/1/2 |
| raise | 1 | 0 | 0 | 1 | 1/1/1/2 |
| zero | 1 | 0 | 0 | 0 | 1/1/1/2 |
| setup | 1 | 0 | 0 | 1 | 1/0/0/2 |
| cleanup | 1 | 1 | 0 | 1 | 1/1/1/2 |
| unmatched | 1 | 0 | 0 | 0 | 0/0/0/1 |
| pool-timeout | 1 | 2 | 1 | 1 | 1/1/1/2 |
| external-timeout | 124 | n/a | n/a | n/a | n/a |

Zero and unmatched produce framework success text but the existing lab.native.runner correctly rejects zero assertions. Setup exception bypasses MethodCleanUp; CleanUp remains an idempotent fallback. Body and cleanup exceptions register a failure entry even with zero failed assertions. Pool timeout observed with worker ready, released and joined; external watchdog 2018 ms, no NATIVE_RESULT. All naturally completed runs have zero leaks.

## Decision
Negative characterization complete in recorded scope; no framework or product code change, no Python removal. Keep isolated process-level orchestration, strict nonzero/zero-assertion/failure-entry gates, and explicit error aggregation after worker join. Do not spend another broad campaign on framework patching before the independent HTTP/wire, SQLite, contract and mutation capabilities. Upstream discussion, if requested, should distinguish total counter races, attribution and unhandled worker errors as separate findings and ask about intended contracts. No general platform qualification. Raw archives stay private.
