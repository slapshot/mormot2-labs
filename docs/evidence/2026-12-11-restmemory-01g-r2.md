# RESTMEMORY-01G-R2 — direct batch diagnostics
2026-12-11. Labs `bbeecc101bfd07d2e6bf098b62e126adc0fe476c`; upstream `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; FPC 3.2.5; Linux x86_64; dynamic SQLite 3.54.1 source ID ending alt1. Archive SHA256 independently verified: `f1665ed2ca57d8afca316ba35a1495f3bab2d3e0c74fa9269e6c3076bcbb94a9`. Raw logs private.

Ordinary tracking regression: 11/11 assertions, 3.16 ms, native runner including HeapTrc PASS. Direct batch diagnostics: 12/14 assertions, 32.85 ms, exit 1, zero unfreed blocks.

| Single forced-ID insert rejected by BEFORE INSERT RAISE(ABORT) | Default | boRollbackOnError |
|---|---:|---:|
| Status | 200 | 200 |
| Raised | 0 | 0 |
| Result count | 1 | 1 |
| Result ID | 42 | 42 |
| SQL rows | 0 | 0 |
| Positive control rows after removing trigger | 1 | 1 |

This supersedes the R1 hypothesis that checking per-row results would detect this rejection. It does not establish multi-row rollback behavior.

## Source audit and candidate corrections (not executed)
At the pin and at the inspected upstream head `d3eb95d0cfcc80f25f6093781800564858f46117` (2026-12-11), [MainEngineAdd](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.sqlite3.pas#L1419-L1465) reads the supplied ID into Result before executing SQL. [InternalExecute](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.sqlite3.pas#L1737-L1820) returns false on SQL errors; LastInsertedID is assigned only on normal execution. MainEngineAdd does not clear Result on the false branch. [Single-op optimization](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.server.pas#L2251-L2315) bypasses buffered insertion unless special options require it, and encPost treats a nonzero returned ID as successful. Candidate minimal fix: append `else result := 0` to the final InternalExecute conditional in MainEngineAdd. This is a source-supported hypothesis, not a qualified fix. Verify direct automatic/explicit ID adds, duplicate ID and batch probes before/after. Do not apply globally or change the baseline.

Separately [TrackChangesAndFlush](https://github.com/synopse/mORMot2/blob/d3eb95d0cfcc80f25f6093781800564858f46117/src/orm/mormot.orm.storage.pas#L3053-L3120) still returns early for empty storage before processing pending deletions. Candidate: remove the count guard and explicitly skip resident iteration when count is zero, while capturing tombstones under lock. Validate empty/no-pending, final deletion, repeated flush, delete+re-add with reused ID. Do not just index an empty array.

Retry semantics need separate design: captured operations must survive failed sends, and concurrent updates must not be overwritten when reconciling. boRollbackOnError does not solve partial commits across transaction chunks or ambiguous remote outcomes. No crash durability claim.

Next gate R3: opt-in `add-diagnostic` strict tests direct ORM Add with automatic and explicit ID, raw SQL rejection control, duplicate explicit ID and unchanged original SQL payload. Candidate NOT RUN. Runtime at current upstream head remains unverified. No upstream change.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3).
