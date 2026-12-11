# RESTMEMORY-01G-R1 — qualification evidence (2026-12-11)

## Provenance
Labs commit `67d083b61755a4f2a8d86f39db14b48483da822f`; upstream `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; FPC 3.2.5 Linux x86_64; dynamic SQLite 3.54.1, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Archive SHA256 independently matched: `bd5279c8920cfb63263688f4e9c081b21bb28cf74b8e6cf304f2ddada4c1db75`. Raw logs and private paths are not published.

| Probe | Assertions | Failed | Exit | Unfreed blocks | Elapsed |
|---|---:|---:|---:|---:|---:|
| LastRowDeletion | 6 | 3 | 1 | 0 | 46.46 ms |
| FailedInsertRetry | 4 | 3 | 1 | 0 | 9.78 ms |

Ordinary tracking control: operator-reported 11/11 assertions, 3.19 ms, zero unfreed blocks; not included in this archive. Other labs are not certified by this evidence.

```text
ISSUE3 flush_success=1 source_count=0 target_count=1
ISSUE3_FAILURE returned_success=1 raised=0 target_count=0
ISSUE3_RETRY returned_success=1 target_count=0
```

The expected invariants fail: last-row deletion is not propagated, including on another empty flush; a rejected insert reports success and retry without new mutations leaves target empty. No proof of power-loss durability, concurrency or behavior on later upstream revisions.

## Source interpretation
[TrackChangesAndFlush](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.storage.pas#L3048-L3113) returns early for empty source, constructs a default batch, clears tracked state, and uses the one-argument BatchSend overload. [IRestOrm.BatchSend contract](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.core.pas#L1120-L1136) distinguishes HTTP 200 from per-operation success and recommends inspecting Results or using boRollbackOnError. Thus the default batch itself is not necessarily defective; source-level explanation must be verified by direct batch experiment. The opt-in `batch-diagnostic` candidate tests the same rejected single insertion with default/strict options and a positive control after trigger removal. It does not test multi-row rollback or uncertain commit. NOT RUN.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3) remains open. No upstream or product changes.
