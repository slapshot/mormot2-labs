# RESTMEMORY-C4-01C — Official headless regression runner

**Status: first execution BLOCKED during the official build; corrected runner published, full comparison pending rerun.** C4-01B passed its bounded native gate. This is the next required gate before C4-01 can close and before any C4-02 optimization.

## Why this gate

The official mORMot2 regression project is `test/mormot2tests.dpr`. Its ORM suite includes `TTestSqliteMemory.StorageTrackChanges` in `test/test.orm.sqlite3.pas`, as well as ORM, SQLite, client/server and multithreaded tests. The official-to-C4 framework diff is independently confirmed to contain only `src/orm/mormot.orm.storage.pas`; the test project and relevant ORM/thread test units are identical across official, C3 and C4.

## Revisions

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`

## Execution protocol

[Runner](../../scripts/qualify-restmemory-c4-01c.sh), SHA-256 `af7d075e7b6f0985e1f09cbb6f4f6f4361e665f1d222881fd2c0712d96b7d96c`.

- Three isolated detached worktrees, three independent builds and three sequential full headless runs. No source modifications.
- FPC 3.2.5, x86-64 O3 and mORMot x64mm configuration, matching the prior FULL-R1C profile.
- Explicit `NOSQLITE3STATIC` is intentional: the upstream test project otherwise selects its bundled static SQLite 3.51.2. This gate must use the pinned dynamic SQLite 3.54.1 alt1 library/source ID, as did the earlier comparative work.
- OpenSSL 4.1.1, pinned FPC launcher/compiler, SQLite library and the three static support objects are checked before work begins.
- Each executable is built and run under a short `/tmp` path to avoid the previously observed Unix-domain socket path-length failure. Runtime temp directories are also short.
- Run command: `mormot2tests --nontp --fullthreads`. No Oracle credentials or external database credentials are supplied; UI coverage is not built.
- The parser requires 21 group summaries per variant, identical group names, zero failures in every group, reconciliation of group totals with the overall assertion count, a successful final terminator and exit code zero. Assertion totals may vary in time/concurrency-sensitive tests; equality of totals is not required.
- The runner uses `core.whitespace=cr-at-eol` for the upstream CRLF Pascal source, preserving all other whitespace checks without rewriting source files. It also explicitly includes and verifies the ECC/JOP unit directories referenced by the official test DPR. The runner creates a local evidence archive even on failure. Raw logs, host metadata and archives remain local under `build/evidence`, per repository policy. Only aggregate results and revision-specific checksums should be published.

## Static source/lifecycle review — PASS (15 December, source-level)

The official-to-C4 diff is confined to the storage unit; C4 extracts three cohesive operations without changing the C3 algorithm:
- Flush admission remains in `TrackChangesAndFlush`: under StorageLock it rejects overlapping flushes, blocks unresolved snapshots unless explicitly authorized for replay, snapshots the tracking offset and marks the flush running before releasing the lock.
- `CaptureTrackedChanges` keeps discovery and capture within the same StorageLock interval. It publishes the owned payload and expected outcomes before clearing deletion IDs/dirty masks. A capture failure leaves the source dirty state intact. Discovery is intentionally not split into a second pass/helper: it shares the capture lock and traversal invariants.
- `SendTrackedChanges` copies the retained snapshot into a writable wire buffer, sends outside StorageLock and validates HTTP status, result cardinality and every expected result.
- `CompleteTrackedChanges` reacquires StorageLock, clears the snapshot only on success, and always releases the running flag. The outer nested finally invokes it even if batch destruction raises.
- `TrackChangesUnresolved`, `TrackChangesResolve` and `TrackChanges` configuration all reject or hide in-flight state. Mutations during the unlocked send may set new dirty bits without altering the in-flight snapshot.

This is static review plus the C4-01B runtime probes, not a proof for concurrent destruction of the storage object; that lifetime scenario remains unsupported/out of scope. The decomposition is considered sufficient for C4-01; adding more wrappers would not establish a distinct invariant.

## First execution — blocked at build

The first two full executions passed dependency preflight and source integrity checks, but the official build stopped because the FPC unit search path omitted `src/tools/ecc` and `src/tools/jop`, both explicitly referenced by `test/mormot2tests.dpr`. No test suite ran. The corrected runner adds and verifies both source directories and logs their hashes. See the exact archive SHA-256 values and failure record in `PROGRESS.md`.

## Limits

This is a headless available-suite regression, not a performance benchmark or universal backend certification. Oracle is not exercised without credentials; DuckDB server coverage may have no assertions; UI is excluded. It does not test concurrent destruction of a live storage object. Static source/lifecycle review PASS as above. The official headless comparison remains the last C4-01C execution gate; concurrent destruction remains out of scope.

Historical FULL-R1C (14 Dec) already reported zero failures for official and C3, but this gate rebuilds and reruns all three revisions in one controlled session so C4 is compared against fresh controls. No merge, upstream push, product integration or algorithm optimization is authorized by this runner.
