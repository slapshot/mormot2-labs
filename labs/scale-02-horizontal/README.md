# SCALE-02A — Native ORM replication: source review and candidate gate

Status: LOCAL FUNCTIONAL PASS (2026-12-14). Pin: `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`. No dependency changes.

## Native mechanism
- [TRecordVersion](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.base.pas#L150-L160) is a distinct Int64 type, not a wall clock or a global transaction ID.
- [Upstream regression](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/test/test.orm.sqlite3.pas#L649-L855) exercises local and WebSocket paths, inserts, batches, deletes, updates and primary reopen.
- [ORM implementation](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/orm/mormot.orm.server.pas#L777-L1071) reconstructs the per-table maximum from surviving rows and deletion markers (TOrmTableDeleted). Pull reads versioned rows and deletion markers, merges by version, applies a native batch. -1 means error; zero may be valid. This is state convergence, not an ordered event log. Multiple updates to one row may coalesce.
- [Push API](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/rest/mormot.rest.server.pas#L2329-L2381) supports bidirectional transport. Initial catch-up precedes subscription; a stale subscription version is rejected. Lifecycle, callback delivery, transactional notification timing and recovery remain unqualified here.
- Direct SQL bypass is an explicit negative control. Do not equate the current version with durable commit, cross-table atomicity, event delivery or proof of freshness. Mixed paginated reads, concurrent mutations, deletion retention and primary epoch/reset need separate investigation.

## A acceptance
The version property is not an ORM simple field; verification uses explicit full-field retrieval, not default ID retrieval. Exact table cardinalities and runtime SQLite identity are also recorded. Mixed paging is intentionally excluded from A: the source issues separate limited row/deletion queries, whose watermark interaction requires its own test.
Two private SQLite files, same process, single writer, no concurrent mutation, native pull with default unbounded chunk on a tiny synthetic fixture. WAL/FULL configuration; no power-loss claim. Primary/replica roles are explicit, ORM hidden; each node owns its server and temporary DB. Assertions cover initial empty convergence, stable repeat, inserts, repeated updates, stale read before pull, delete including last rows, row ID/payload/version, raw SQL negative control, rejected wrong-role/self calls. No network, read model, failover or throughput test in A. No custom replicator.

Run only:
```bash
export LAB_MORMOT_SHA=18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff
bash scripts/qualify-scale-02a.sh
```
Set MORMOT_DIR and FPC_BIN to the established toolchain. The targeted runner records the actual revision, SQLite version/source ID, native assertions, HeapTrc, exit status, log archive and SHA256, including failed builds. A missing native log or HeapTrc prevents PASS. A failure is an investigation result, not a reason to weaken the gate. B will add reopen, transport, bounded paging, catch-up and readiness; C proxy/read scaling; D resident models; E HA analysis. No product modifications.

## Executed result
[Evidence](../../docs/evidence/2026-12-14-scale-02a.md): 56/56 assertions, zero HeapTrc leaks, archive SHA256 independently matched, SQLite 3.54.1 alt1. Two SQLite files in one process only. No transport, restart, paging or HA qualification.


## Deferred algorithm review

The broader pull/watermark review is recorded in [REPLICATION-ALGORITHM-REVIEW.md](REPLICATION-ALGORITHM-REVIEW.md). It is static source analysis only; the same-revision chunk-boundary case and Master snapshot race still require dedicated tests. Follow-up is deferred. This ORM replication study is separate from RESTMEMORY C4 / TrackChangesAndFlush.
