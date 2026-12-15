# SCALE-02 — ORM replication algorithm review

**Status: STATIC SOURCE REVIEW ONLY — DEFERRED (2026-12-15).** No framework source changes, builds, native tests, benchmarks, transport runs or upstream patch were produced by this review.

This review concerns the ORM Master/Slave pull path, especially **TRestOrmServer.RecordVersionSynchronizeSlaveToBatch**. It is a separate workstream from RESTMEMORY Lab 53 C4, which studies **TRestStorageInMemory.TrackChangesAndFlush**. Do not merge the two investigations.

## Source baseline

Inspected upstream mORMot2 commit [bc7ee7cdfb049f7a72858faacfe749cb41928953](https://github.com/synopse/mORMot2/commit/bc7ee7cdfb049f7a72858faacfe749cb41928953), version 2.4.18760 (2026-12-15).

Relevant sources:
- [ORM server: version counters, tombstones and pull merge](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/orm/mormot.orm.server.pas)
- [SQLite ORM: MainEngineUpdateField](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/orm/mormot.orm.sqlite3.pas)
- [REST server: RecordVersionHandle and push setup](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/rest/mormot.rest.server.pas)
- [SOA callback implementation](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/soa/mormot.soa.server.pas)
- [Upstream regression test: TestMasterSlaveRecordVersion](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/test/test.orm.sqlite3.pas)
- [SAD Chapter 12 — change tracking and versioning](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/docs/mORMot2-SAD-Chapter-12.md)

## Findings supported by source

1. **Per-table revision counters.** TRecordVersion is a distinct Int64 type. The server maintains the current revision by ORM table; it is not a wall-clock timestamp or a global transaction ID.

2. **Deletion tombstones and model ordering.** TOrmTableDeleted stores deletion markers using an ID encoding that includes the table index. The pull method computes the local tableindex and the master's sourcetableindex separately, then remaps the marker for the local model. The two models therefore do not need identical table order; the relevant ORM table classes must exist in both models.

3. **Two separately limited reads are merged.** The pull method reads updated rows using a predicate equivalent to RecordVersion > watermark ORDER BY RecordVersion, and reads deletion markers through a separate query. MaxRowLimit is applied to each result set independently. The method then merges the two streams by revision into a TRestBatch and advances the returned watermark while consuming the merged items. This is the area implicated by the existing B1 paging failure.

4. **A bulk field update can assign one revision to multiple records.** In SQLite's MainEngineUpdateField, the affected IDs are collected first. For a versioned table, the multi-row SQL UPDATE computes one RecordVersion value and assigns it to all selected rows. Therefore distinct records can legitimately share the same revision.

   **Paging hazard:** if a limited pull cuts through such a same-revision group, the first returned row can advance the watermark to that revision. The next pull uses the strict predicate RecordVersion > watermark, so remaining rows with the same revision are no longer eligible. This hazard follows from the inspected source paths, but this exact same-revision boundary case has **not yet been isolated in a dedicated Labs regression test**. Do not claim that it is the proven cause of every B1-R1 failure.

5. **Per-row existence lookup in the merge.** For incremental updates, the current implementation calls OneFieldValue(Table, 'ID', ...) while processing each updated row to choose Add versus Update. This is a potential N+1 query cost. It is an optimization candidate only after correctness is established and measured.

6. **Push startup has a catch-up/subscription guard.** RecordVersionSynchronizeSlaveStart repeats pull catch-up, then subscribes using the reached revision. The Master rejects a stale revision; the Slave retries catch-up/subscription. Preserve this protection when studying the real-time path.

## Hypotheses requiring reproduction

- **Master read-snapshot race:** updated rows and tombstones are obtained through separate Master calls; the inspected pull method does not visibly establish one shared Master read snapshot for both. A concurrent update after the first query and a later delete visible to the second query could allow the watermark to pass an update absent from the first result. This is a source-level hypothesis, not a reproduced defect. A deterministic barrier-controlled test is required.
- **Cross-table consistency:** the revision cursor is per table. Do not infer atomic multi-table replication or a distributed Unit of Work from per-table convergence.
- **Optimistic concurrency:** a version field is available as a concurrency token, but the presence of TRecordVersion alone does not mean every stale ORM update is automatically rejected. Application-level comparison/contract must be verified.

## Existing evidence and deferred test backlog

The current Labs ledger records B1 lifecycle PASS, mixed paging FAIL, and B1-R1 direct ORM reproduction on both the recorded pin and selected upstream master: 22/368 failures, with limits 1/2 failing and 0/3 passing. See [B1-R1 evidence](../../docs/evidence/2026-12-15-scale-02b1-r1.md). That evidence remains authoritative for the executed tests; this document adds source-review findings, not new test results.

When SCALE-02 is resumed, the next useful tests are:
- same-revision multi-row update split across a chunk boundary;
- limits 1 and 2 with updates and tombstones interleaved;
- deterministic Master mutation between the updated-row and tombstone reads;
- batch update paths and repeated catch-up;
- push catch-up/subscription race, disconnect and restart;
- only after correctness, measure the per-row existence lookup and alternatives.

## Decision and resumption order

This campaign is **deferred by operator decision** while higher-priority projects are active. No dates or background execution are scheduled.

On resumption:
1. Reproduce the same-revision group hazard independently of the existing B1-R1 case.
2. Design a watermark-safe paging contract. Candidate approaches include completing an entire revision group even when it exceeds the nominal row limit, or using a composite cursor such as (RecordVersion, ID). Assigning a distinct revision per row is another possible direction, but changes write-side cost/semantics and must not be assumed compatible. No approach is selected yet.
3. Reproduce or reject the Master snapshot-race hypothesis.
4. Qualify B1 correctness before starting B2 inter-process HTTP; only then proceed to push/reconnect and later proxy/read-model/HA gates.
5. Benchmark N+1 removal and other optimizations only after the correctness contract is stable.

No changes to Heartbeat, no production integration, no upstream patch and no merge to Labs dev or main are part of this deferred review.
