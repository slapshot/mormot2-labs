# RESTMEMORY — Lab 53 family
[Italiano](RESTMEMORY.it.md)

Status: Lab 53 source audit and experimental programs remain separate from product code. The C4-02B tracking/flush candidate passed its pinned native and paired performance qualification; broader persistence durability, crash recovery, concurrency and integration gates remain open. The numbering avoids the historical roadmap's 45–52 reservations. No production code or infrastructure is included. Initial inspection pin: `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; no global dependency pin change.

## Source audit
- [FullMemory server](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/rest/mormot.rest.memserver.pas): one storage per model class, restricted SQL, explicit file snapshot and destructor save.
- [Storage](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.storage.pas): ID hash, unique-field hash, ordinary field scans, caller-owned copies vs lock-protected resident references. Upstream guidance limits intended use to roughly 100,000 rows and excludes disk ACID guarantees.
- [Official regression](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/test/test.orm.core.pas#L173-L330): CRUD, batching, basic SQL and file reopen; not a crash/durable write-behind qualification.
- [TrackChangesAndFlush](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.storage.pas#L3048-L3113): build batch under storage lock, send after unlock. Empty source can skip queued deletions; dirty flags cleared before send outcome. [Issue #3](https://github.com/slapshot/mormot2-labs/issues/3). Hypotheses, not confirmed bugs.
- [Synopse forum: hybrid SQLite/memory](https://synopse.info/forum/viewtopic.php?pid=36291): practical small static table use, direct CRUD and virtual-table join cache distinction. Not evidence of write-behind durability.
- [UpdateFile](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.storage.pas#L4279-L4311): deletes previous file then writes replacement. Test crash behavior before designing an atomic replacement.

## Existing work
Reuse Lab 03 (ORM), 23C2 (timed batch/single writer), 24B (dirty tracking/rollback), 25 (FullMemory SOA host), 38 (resident BOM/unit of work). Review remaining historical labs and actual source before implementing advanced gates. No redundant queue or cache adapter yet.

## Experimental BOM
```mermaid
classDiagram
  TMemoryFixture *-- TRestServerFullMemory
  TRestServerFullMemory *-- TRestOrmServerFullMemory
  TRestOrmServerFullMemory *-- TRestStorageInMemory
  TRestStorageInMemory *-- TOrmLabMemoryItem
  TTrackingFixture *-- TMemoryFixture
  TTrackingFixture *-- TRestServerDB
  TRestStorageInMemory ..> TRestBatch : captures changes
  TRestBatch ..> TRestServerDB : BatchSend via IRestOrm
```
The TOrm entity is a synthetic persistence record; no domain object or production contract is coupled to ORM. Source destruction precedes destination destruction. Borrowed objects require a storage lock and caller-owned copies require explicit release.

## Gate matrix
| Gate | Scope | Status |
|---|---|---|
| 00 | Source audit and upstream test review | Partial |
| 01A / 53A | CRUD and ownership | Candidate |
| 01B / 53B | Storage search and identity | Candidate |
| 01C / 53C | Sequential ORM baseline 1k/10k/100k, RSS/HWM; comparative/lock metrics pending | Candidate partial |
| 01D / 53D | JSON/SynLZ snapshots | Candidate |
| 01E / 53E | Tracking and normal flush; C4-02B prefix-reuse candidate qualified. Strict issue/retry and broader lifecycle probes remain separate | C4-02B PASS; broader scope open |
| 01F | Concurrent flush, barriers, one writer | Planned |
| 01G | First strict rejected INSERT/retry probe in 53E; uncertain commit and other faults pending | Candidate partial |
| 01H | SQLite disk, tmpfs, :memory: comparative baseline | Planned |
| 02A–D | Group commit, backpressure, journal/replay, hybrid consistency | Conditional |
| 03A–E | Lifecycle, SIGTERM/SIGKILL, boot ID, atomic snapshots, soak | Planned |
| 04 | Integration prototype | Conditional |

Do not build speculative infrastructure until native semantics are established. Use 1/2/4/8/16 producers only after sequential correctness. Benchmarks must separate accepted, committed and recoverable counts, p50/p95/p99, lock time, RSS/PSS, IO wait and recovery. No claims before execution.

## C4-02B — qualified tracking/flush optimization

[C4-02B results and evidence](evidence/2026-12-15-restmemory-c4-02b-results.md): 1,708/1,708 native assertions, 26 clean HeapTrc reports, 150 benchmark processes and 24 matched pairs per cardinality. At 100k rows, single-middle, single-last and sparse-tail improved by 38.571%, 53.392% and 40.279% respectively, each in 24/24 pairs. The candidate changes only two loop starting positions in `CaptureTrackedChanges`; it does not establish disk durability or crash-recovery guarantees. The framework branch remains isolated pending a separate integration decision.

## Contracts and lifecycle
ACK post-commit is distinct from RAM admission. Group commit preserves post-commit ACK; write-behind changes the loss window; journal-first requires a durable, replayable record before ACK. A successful native flush return is not sufficient proof of durability. SIGKILL is not power loss. All destructive tests use isolated fixtures. No production integration until contracts and recovery oracles are explicit.

## First qualification
```bash
export LAB_MORMOT_SHA=18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff
export LAB_SQLITE_MODE=dynamic
# MORMOT_DIR, FPC_BIN, LD_LIBRARY_PATH are operator-selected existing paths.
bash scripts/test-native.sh 53a-restmemory-crud 53b-restmemory-storage 53c-restmemory-benchmark 53d-restmemory-snapshot 53e-restmemory-tracking
```
Run strict issue probe separately; see 53E README. Keep raw logs private, capture exact toolchain, SQLite source ID, run parameters, status, heap trace and SHA256 in local evidence. Current source-only review cannot certify build, runtime or leak status. Book chapter draft follows after native gate, with theory separated from measured evidence.

## Evidence 2026-12-11

[RESTMEMORY-01G-R1](evidence/2026-12-11-restmemory-01g-r1.md): both anomalies reproduced at pin. New opt-in `batch-diagnostic` compares default and boRollbackOnError, candidate NOT RUN.

## R2 / R3 — Explicit-ID insertion

[RESTMEMORY-01G-R2](evidence/2026-12-11-restmemory-01g-r2.md): single-operation batch reports a positive ID despite SQL rejection, even with boRollbackOnError. Opt-in `add-diagnostic` isolates direct Add and duplicate ID; NOT RUN.

## R3 — Direct ORM Add

[RESTMEMORY-01G-R3](evidence/2026-12-11-restmemory-01g-r3.md): forced-ID and duplicate-ID false success reproduced without a batch; patch not yet qualified.

## R4 — local A/B qualification of Patch A

Run `bash scripts/qualify-restmemory-patch-a.sh` from the Labs checkout after updating this feature branch. This is an opt-in experimental gate, not a normal native suite. It uses two isolated framework worktrees and one isolated Labs worktree under the operator's worktrees directory. Fixed source baseline: d3eb95d0cfcc80f25f6093781800564858f46117. The only candidate change is returning zero from MainEngineAdd when InternalExecute fails. The patch is committed locally, never pushed. FPC 3.2.5 and SQLite 3.54.1 alt1 are required to match R3. Expected matrix: ordinary 11/11 both, direct Add and direct Batch 12/14 original and 14/14 candidate, final deletion 3/6 and retry 1/4 both. A nonzero probe exit is accepted only with the expected native assertion count, failure count, matching SQLite source ID, and zero unfreed blocks; a mismatch is an unexpected result requiring analysis. Evidence and local worktrees are retained. The candidate must still undergo runtime and broader regression qualification before upstream submission. No test execution claimed.

## R4 — Verified results

[RESTMEMORY-01G-R4](evidence/2026-12-11-restmemory-01g-r4.md): A/B gate completed exit 0, 98 assertions, ten expected outcomes and zero leaks; Patch A qualified for direct Add and single-operation batch. Broader regression, deletion and retry remain open.

## R4B — Verified extended regression

[RESTMEMORY-01G-R4B](evidence/2026-12-11-restmemory-01g-r4b.md): 30/30 suites and 998/998 assertions, zero leaks. Eight-worker parallel build candidate available; speedup not yet measured.

Eight-worker R4B follow-up verified: 30/30 suites, 998/998 assertions, 49 s parallel build wall time; see the linked evidence for timing caveats.

## R5 — independent Patch B candidate (NOT RUN)

`bash scripts/qualify-restmemory-patch-b.sh` creates isolated framework and Labs worktrees for the same R4 baseline d3eb95d0 and a local-only candidate touching only mormot.orm.storage.pas. Patch A is deliberately absent. The early return requires both no resident records and no queued deletions; empty traversal avoids indexing an empty array; a nil logging interface falls back to the class logger if batch send reports failure. The latter is defensive and is not qualified by the successful deletion probes. This does not change dirty-state retention, per-row result handling or retry semantics. Two independent full builds run concurrently; native probes run sequentially. R4 SQLite library hash is checked before worktree creation, source ID in each probe. The new `empty-deletion` probe checks fresh empty storage, a sole deletion, multiple pending deletes, repeated empty flush, and repopulation (17 assertions predicted). Expected original -> Patch B: ordinary 11/11 -> 11/11; issue3 3/6 -> 6/6; empty-deletion 13/17 -> 17/17; direct Add and Batch 12/14 each unchanged; failed flush/retry 1/4 unchanged. All predictions pending runtime verification. No upstream submission.

## R5 — Initial runtime evidence

[RESTMEMORY-01G-R5](evidence/2026-12-12-restmemory-01g-r5.md): native matrix confirmed, 132 assertions, zero leaks. Gate exit 1 due to source-ID log interleaving; buffering correction pending rerun.

R5 formal PASS verified; see the linked evidence. Run `bash scripts/qualify-restmemory-patch-b-regression.sh /path/to/completed/restmemory-r5-worktree-directory` for the targeted 15-suite-per-variant regression (default eight build workers). Pending execution.

## R5B — Verified extended regression; R5C candidate

[RESTMEMORY-01G-R5B](evidence/2026-12-12-restmemory-01g-r5b.md): 30/30 suites, 998 assertions, zero leaks, 50 s parallel compilation. R5C: `bash scripts/qualify-restmemory-patch-b-logger.sh /path/to/qualified/restmemory-r5-worktrees` (new targeted fault probe; NOT RUN).

## R5C — Verified fault injection

[RESTMEMORY-01G-R5C](evidence/2026-12-12-restmemory-01g-r5c.md): exit 0, 34 assertions, four expected outcomes, zero leaks. Patch B returns False without exception on injected pre-SQL batch failure; retry remains open.

## R6A — Retry contract candidate

[RESTMEMORY-01G-R6A](evidence/2026-12-12-restmemory-01g-r6a.md): NOT RUN; `bash scripts/characterize-restmemory-patch-c.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6A verified; R6B candidate

R6A verified: 29 assertions, three expected failures, zero leaks. R6B NOT RUN. [R6B](evidence/2026-12-12-restmemory-01g-r6b.md): `bash scripts/characterize-restmemory-patch-c-transactions.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6B verified; R6C candidate

R6B verified: 32/32, zero leaks. R6C NOT RUN. [R6C](evidence/2026-12-12-restmemory-01g-r6c.md): `bash scripts/characterize-restmemory-patch-c-tracking.sh /path/to/qualified/restmemory-r5-worktrees`.

## R6C verified; R7A candidate

R6C verified: 62 assertions, six expected failures, zero leaks. R7A NOT RUN. [R7A](evidence/2026-12-12-restmemory-01g-r7a.md): `bash scripts/qualify-restmemory-patch-c1.sh /path/to/qualified/restmemory-r5-worktrees`.

## R7A verified; R7B candidate

R7A verified: 253 assertions, 17 expected outcomes, zero leaks. R7B NOT RUN. [R7B](evidence/2026-12-12-restmemory-01g-r7b.md): `bash scripts/qualify-restmemory-patch-c1-concurrency.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7B verified; R7C candidate

R7B verified: 123/123 assertions, four executions, zero leaks. R7C NOT RUN. [R7C](evidence/2026-12-12-restmemory-01g-r7c.md): `bash scripts/qualify-restmemory-patch-c1-capture.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7C verified; R7D candidate

R7C verified: 157/157 assertions, five executions, zero leaks. R7D NOT RUN. [R7D](evidence/2026-12-12-restmemory-01g-r7d.md): `bash scripts/benchmark-restmemory-patch-c1.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D first attempt failed; R7D1 diagnostic candidate

R7D exit 1 on first AB warmup; candidate not executed. R7D1 NOT RUN. [R7D1](evidence/2026-12-12-restmemory-01g-r7d1.md): `bash scripts/diagnose-restmemory-patch-c1-bench.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D1 diagnostic result; R7D2 candidate

R7D1: debug 6/6, release 0/6; incorrect masks before destination parsing. R7D2 NOT RUN. [R7D2](evidence/2026-12-12-restmemory-01g-r7d2.md): `bash scripts/diagnose-restmemory-field-masks.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D2 diagnostic result; R7D3 candidate

R7D2: 290/336, all resident tracking cases fail. R7D3 NOT RUN. [R7D3](evidence/2026-12-12-restmemory-01g-r7d3.md): `bash scripts/diagnose-restmemory-mask-union.sh /path/to/qualified/restmemory-c1-worktrees`.

## R7D3 diagnostic result; R7D4 candidate

R7D3: 507/576, both variants rejected, direct tracking 72/72. Found uninitialized local mask in EngineUpdate. R7D4 NOT RUN. [R7D4](evidence/2026-12-12-restmemory-01g-r7d4.md): `bash scripts/qualify-restmemory-engine-mask.sh /path/to/qualified/restmemory-c1-worktrees`.

R7D1 additional reproduction (13:00 archive) verified on Labs 0ce450ad: same AB/ABC1 failure, six debug pass / six release fail. See R7D1 evidence; R7D4 remains pending.

## R7D4 verified; R7D5 and R7D6 candidates

R7D4 PASS, 744/744 candidate assertions, 24/24 candidate executions, original defects reproduced; no HeapTrc in this run. [R7D5](evidence/2026-12-12-restmemory-01g-r7d5.md): `bash scripts/qualify-restmemory-engine-mask-isolated.sh /path/to/engine-mask-candidates-directory`. After R7D5, [R7D6](evidence/2026-12-12-restmemory-01g-r7d6.md): `bash scripts/benchmark-restmemory-patch-c1-d.sh /path/to/engine-mask-candidates-directory`. Both NOT RUN.

R7D5 first attempt: exit 1 due to two short upstream suites after bad masks; candidates 496/496 and 17/17 executions, all 17 heap traces zero unfreed blocks. Runner R1 distinguishes only the two observed abort signatures; rerun NOT RUN. No framework change.

## R7D5 R1 and R7D6 verified

[R7D5](evidence/2026-12-12-restmemory-01g-r7d5.md) formal PASS, 496/496 candidate assertions, 17/17 candidate executions, 17 HeapTrc zero unfreed blocks. [R7D6](evidence/2026-12-12-restmemory-01g-r7d6.md) 36/36 workloads, 30 measured runs, PASS. See [current progress](../PROGRESS.md) for exact revisions and next R7E task (not implemented/run).

## R7E verified

[R7E](evidence/2026-12-12-restmemory-01g-r7e.md): 30/30 builds, 40/40 native executions, 1370/1370 assertions, 40 HeapTrc reports zero unfreed blocks, exit 0. Previous orchestration failures retained. See [current progress](../PROGRESS.md) for next upstream report preparation.
