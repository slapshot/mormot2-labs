# RESTMEMORY-01G-R6B — transaction-boundary characterization (NOT RUN)

Source at d3eb95d0: [TRestOrmServerBatchSend.ExecuteValue, AutomaticCommit, OnError, ParseAndExecute](https://github.com/synopse/mORMot2/blob/d3eb95d0cfcc80f25f6093781800564858f46117/src/orm/mormot.orm.server.pas). AutomaticCommit closes each chunk before the next, OnError rolls back only currently active chunks. Default batch may return 200 despite failed operations. MainEngineUpdate returns ExecuteFmt result. Do not equate boRollbackOnError with whole-batch atomicity.

Use Patch B alone, same provenance guards as R6A. Real SQLite in-memory target seeded with two records. Submit a DELETE followed by an UPDATE rejected by a BEFORE UPDATE RAISE(ABORT) trigger. Explicit boNoModelEncoding tests the JSON PUT path, not optimized tracking encoding; boExtendedJson retained. Verify status, row results, exact SQL identity/payload, transaction closure, and positive update control after dropping trigger.

| Configuration | Predicted status | Deleted row | Updated row |
|---|---|---|---|
| Default, 10000 rows/transaction | 200, per-row failure | absent | original |
| Strict, 10000 rows/transaction | non-200 | present (rollback) | original |
| Strict, 1 row/transaction | non-200 | absent (previous commit) | original |

21 native assertions expected, 11 ordinary control, one full build. Predictions pending. No new framework patch, no retry guarantee, no production access. Next: test actual optimized tracking encoding and design a bounded, explicit failure contract; unknown outcomes cannot be inferred solely from status. Preserve existing native test coverage.
