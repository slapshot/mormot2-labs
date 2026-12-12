# RESTMEMORY-01G-R6A — persistence retry contract (candidate, NOT RUN)

## Dependency policy
Keep Heartbeat on its existing official pinned revision. The lab baseline d3eb95d0 and the independent A and B candidates are retained, not used as production pins. Their reproducible patch scripts and local commits are preserved. Requalify future official corrections against the same tests; do not silently advance a dependency or substitute a patched checkout for official upstream. A temporary versioned fork is conditional on product need and combined qualification, not adopted now.

## Source findings
At [d3eb95d0 TrackChangesAndFlush](https://github.com/synopse/mORMot2/blob/d3eb95d0cfcc80f25f6093781800564858f46117/src/orm/mormot.orm.storage.pas), deleted IDs and field bitsets are cleared while collecting a batch, before the destination reports its outcome. BatchSend without Results cannot prove every operation succeeded. A status failure also does not necessarily mean nothing was applied. A simple requeue can therefore replay committed operations or overwrite newer mutations. Do not equate transport success, row outcomes, commit acknowledgement and crash durability.

## First experimental increment
Use exact independent Patch B e69013e0 to eliminate the empty-delete and logger confounders. Patch A is not needed for this particular pre-SQL fault and successful single insert; it remains absent. Native test subclass from R5C now also counts submissions and can replace a successful underlying response with 503. Real SQLite in-memory target, synthetic records, no HTTP/network or disk crash simulation.

| Probe | Predicted native result |
|---|---:|
| Ordinary tracking | 11/11 |
| Mixed add/update/delete, reject before SQL then retry | 7/10 |
| Applied single insert, injected lost reply, inspect next flush | 8/8 |

The mixed probe compares exact SQL IDs and fields before/after, with no new source mutation during retry. Three predicted failures: no resubmission, incorrect new payload set, deleted ID still present. The lost reply probe establishes SQL already changed even though flush reports failure; second-flush submission count is diagnostic only, not a normative retry contract. Gate PASS means predictions reproduced, not defect fixed. One full build; 29 assertions expected; no production access.

## Proposed contract and follow-up
Distinguish known-not-applied, confirmed applied, partial/unknown. Keep immutable in-flight batch metadata separate from newer dirty changes, serialize flush admission and define merge/identity reuse behavior. For unknown outcomes reconcile with destination or use a destination-backed idempotency contract before replay; do not assume strict batch options alone ensure atomicity (transaction chunking and engine-specific errors must be checked). Scope the first actual patch after measured R6A, then qualify per-row errors, transaction boundaries, barriers during send, concurrent mutation/deletion/reinsert, bounded memory and recovery. No claim of crash durability. No framework change in R6A.

## Verified runtime result — 2026-12-12

Archive SHA256 independently matched: `41a0cc3d35123e05353f60e4942dddb2234d9e12c792e1b17dff9a5cfcfe694b`. Labs `205c2e279dc52fa2b7ca4ebb92e1e7d73123c034`; original d3eb95d0cfcc80f25f6093781800564858f46117; local independent Patch B e69013e03f20ef53db15f508befbf07a8710b33e. FPC 3.2.5, SQLite 3.54.1 alt1 source ID matched in all logs; library SHA256 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a. One build, 10 s; native phase 0 s at integer resolution. Gate exit 0. Ordinary 11/11; mixed retry 7/10, exit 1 expected; lost reply 8/8. All three heap traces zero unfreed blocks. 29 assertions, 26 pass, three expected failures. Mixed retry reports success=1 retry_calls=0 target_rows=2 old_matching=2 new_matching=0; lost reply reports retry_success=1 retry_calls=0 target_rows=1. Confirmed loss of tracked pending work after a known pre-SQL rejection; successful lost-reply insert is already present despite False. No Patch C implementation yet, no crash or network simulation.
