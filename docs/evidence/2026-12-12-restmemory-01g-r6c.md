# RESTMEMORY-01G-R6C — actual tracking partial failure (candidate, NOT RUN)

R6B measured status 200 with per-operation 200/304; strict transaction rollback was limited to the active chunk. R6C exercises the unmodified TrackChangesAndFlush path of the already qualified independent Patch B. No forced JSON PUT encoding and no injected send rejection: a real SQLite trigger rejects the source's UPDATE after a successful DELETE. The existing native ORM subclass observes the actual status and copies returned row results without modifying them. Expect status 200, a successful delete result and a non-200 update result (source ProcessPutHexID may return 404 on error; single-operation fallback differs). The exact result is recorded, not assumed. After removing the trigger, retry without new source mutations.

Expected current behavior: the first flush returns True despite partial failure; the next flush returns True without resubmitting and the old payload remains. Twelve assertions, three expected failures (first false-success, no retry submission, stale payload). Other probes retained: ordinary 11/11, mixed rejection 7/10, lost reply 8/8, partial-batch 21/21. One build, 62 assertions across five probes. PASS means characterization, not correction.

## Design boundary for Patch C

An arbitrary IRestOrm destination has no general proof of non-application after an error. A safe first candidate must not silently discard unresolved work or automatically replay an ambiguous operation. Capture owned immutable operation metadata/payloads, distinguish confirmed outcomes from unresolved ones, and preserve newer changes. For an unresolved batch, return failure until an explicit, verified resolution; automatic retry only with an established non-application or idempotency/reconciliation contract. The exact API and locking strategy remain design candidates, not an implemented solution. Keep destination calls outside the source storage lock; verify flush serialization, failure during capture, partial success, identity reuse, and deterministic concurrent mutation before claiming correctness. No crash durability claim, no production dependency change.

## Verified runtime result — 2026-12-12

Archive SHA256: `c03ddef26c92635b57106cd89bd73347f87e0127cc0cf05f3dc46615c47bac9c` independently matched. Labs `ffac46cd8e697949e2784197a219a3b778f53ceb`, independent Patch B `e69013e03f20ef53db15f508befbf07a8710b33e`, FPC 3.2.5, SQLite 3.54.1 alt1, exact source ID in all eight fixture invocations; library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`. One build: compiler 9.7 s, wall 10 s; 74 warnings, 110 notes. Gate exit 0. 62 assertions, 56 passed, six expected failures; all five heap traces zero unfreed blocks.

| Probe | Passed/total |
|---|---:|
| Ordinary | 11/11 |
| Mixed rejection | 7/10 |
| Lost reply | 8/8 |
| Transaction boundaries | 21/21 |
| Real tracking partial | 9/12 |

Actual tracking status 200, Results=[200,404], flush success=1, rows=1, kept_old=1, deleted_present=0. Retry after removing the trigger: success=1, retry_calls=0, updated=0. The destination exposes the failed UPDATE and tracking discards it. Prior R6A/B results reproduced. No framework change in this run.
