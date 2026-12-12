# R7A — experimental Patch C1: fail-closed unresolved batch (NOT RUN)

Compare combined qualified local A+B against A+B+C1. A is required because a forced-ID SQLite error could otherwise counterfeit a successful per-operation result. B provides final-deletion behavior. Both A and B source commits are unchanged; local cherry-pick and candidate only. No product dependency change.

Candidate replaces tracking capture/send, retains one serialized batch and expected operation results, checks batch status AND exact result count/values, clears captured dirty bits only after complete serialization, sends a distinct copy because the parser mutates it, serializes admission under storage lock and does not hold that lock during BatchSend. New mutations accumulate independently. A failed/ambiguous batch blocks later sends and returns False. Explicit resolution API exposes copied payload and per-attempt generation token: AllApplied=True only after verified/reconciled complete effects; False only after verified no effects, authorizes one replay at next flush. Never infer resolution from HTTP status. Partial outcome requires external reconciliation before confirming all applied. Token scoped to storage lifetime. No automatic replay, no exactly-once guarantee, no durability at crash, no bounded queue/backpressure for new source changes. Destruction with unresolved state remains a risk; no production adoption.

Known design limits: existing TRestBatch enqueue may call destination authorization/cache helpers while source lock is held (no destination send under lock); reentrant mutation during capture, concurrent reconfiguration with unsent dirty state, callback side effects, result truthfulness on other engines, multi-chunk commit/rollback, exception paths, memory and throughput require separate qualification. Expected array currently preallocated by resident+delete count; measure cost. No new framework test claim before native execution.

R7A runner checks qualified A and B commits, creates isolated AB/ABC1 worktrees, preserves line endings and commits locally, compiles both in parallel. Same ordinary/last deletion/empty storage/Add/Batch/logger/transaction controls each. Common c1-blocked: AB 14/21, ABC1 21/21; candidate-only c1-resolve 33/33 predicted (explicit verified none/applied/reconciled partial, newer dirty field, snapshot copy and stale token). The historical R6 retry tests assert automatic resubmission; not silently relabeled or rewritten. They remain characterization of the old contract, whereas R7A uses a deliberately conservative new contract. Subsequent gates must test real concurrent mutations, overlapping flush admission, capture rejection and repeated retry failures; then broad regression. No upstream submission.

## Verified runtime result — 2026-12-12

Archive SHA256 independently matched: `948595c5b41c849240f09d5da8c47de48ec0d55facadebb253f108deb531e3ad`. Labs `f472143bc0de424e3cf235dbe84f06884fc88538`; upstream `d3eb95d0cfcc80f25f6093781800564858f46117`; local combined AB `37b28c0a2f88a062ae572f0d40a5e4ce1740cf91`; local ABC1 `09a975734603a54ec7379bd2933c5eb38db562f0`. Diff confined to mormot.orm.storage.pas. FPC 3.2.5; SQLite 3.54.1 alt1 exact source ID in 37 fixture invocations; library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`. Two builds in parallel, wall 10 s; compiler 10.0/9.6 s, 74 warnings and 110 notes each; native phase 1 s at integer resolution. Exit 0; all 17 native executions matched predictions, all 17 HeapTrc reports zero unfreed blocks.

| Probe | AB passed/total | ABC1 passed/total |
|---|---:|---:|
| Ordinary | 11/11 | 11/11 |
| Last deletion | 6/6 | 6/6 |
| Empty lifecycle | 17/17 | 17/17 |
| Add | 14/14 | 14/14 |
| Batch | 14/14 | 14/14 |
| Delete logger | 6/6 | 6/6 |
| Transaction boundaries | 21/21 | 21/21 |
| Block unresolved | 14/21 | 21/21 |
| Explicit resolution | — | 33/33 |
| Total | 103/110 | 143/143 |

253 assertions, 246 passed, seven predicted AB failures. Resolution cases: verified non-application 14/14, verified application 10/10, reconciled partial 9/9. New mutation after failed send preserved, not yet a real concurrent-send test. R7B candidate exercises actual overlap using barriers. No full upstream suite, crash durability or production adoption.
