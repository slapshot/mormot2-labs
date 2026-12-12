# RESTMEMORY-01G-R6B — transaction-boundary characterization (NOT RUN)

Source at d3eb95d0: [TRestOrmServerBatchSend.ExecuteValue, AutomaticCommit, OnError, ParseAndExecute](https://github.com/synopse/mORMot2/blob/d3eb95d0cfcc80f25f6093781800564858f46117/src/orm/mormot.orm.server.pas). AutomaticCommit closes each chunk before the next, OnError rolls back only currently active chunks. Default batch may return 200 despite failed operations. MainEngineUpdate returns ExecuteFmt result. Do not equate boRollbackOnError with whole-batch atomicity.

Use Patch B alone, same provenance guards as R6A. Real SQLite in-memory target seeded with two records. Submit a DELETE followed by an UPDATE rejected by a BEFORE UPDATE RAISE(ABORT) trigger. Explicit boNoModelEncoding tests the JSON PUT path, not optimized tracking encoding; boExtendedJson retained. Verify status, row results, exact SQL identity/payload, transaction closure, and positive update control after dropping trigger.

| Configuration | Predicted status | Deleted row | Updated row |
|---|---|---|---|
| Default, 10000 rows/transaction | 200, per-row failure | absent | original |
| Strict, 10000 rows/transaction | non-200 | present (rollback) | original |
| Strict, 1 row/transaction | non-200 | absent (previous commit) | original |

21 native assertions expected, 11 ordinary control, one full build. Predictions pending. No new framework patch, no retry guarantee, no production access. Next: test actual optimized tracking encoding and design a bounded, explicit failure contract; unknown outcomes cannot be inferred solely from status. Preserve existing native test coverage.

## Verified runtime result — 2026-12-12

Archive SHA256 independently matched: `3b9ed97742c17496bf4839ee170e8f3a6a80100854538feaf8347f6d5352c5e1`. Labs `3eba3ff7f61000a5a4f73f48661505da39d60578`, independent Patch B `e69013e03f20ef53db15f508befbf07a8710b33e`, FPC 3.2.5, SQLite 3.54.1 alt1 with matching source ID in all five fixture invocations and library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`. One build: compiler 9.8 s, wall 10 s; 74 warnings, 110 notes. Gate exit 0. Ordinary 11/11 (3.21 ms), partial batch 21/21 (3.66 ms), both HeapTrc reports zero unfreed blocks.

| Mode | Status | Results | Rows | Original A | B present |
|---|---:|---|---:|---:|---:|
| Default, 10000 | 200 | 200, 304 | 1 | 1 | 0 |
| Strict, 10000 | 666 | none | 2 | 1 | 1 |
| Strict, 1 | 666 | none | 1 | 1 | 0 |

All 32 assertions passed, all predicted transaction outcomes confirmed, no active transaction left, all positive controls passed. Strict rollback only affects the active chunk in the tested scenarios; not a new defect claim. Explicit JSON PUT path only. No framework change. Raw logs remain private.
