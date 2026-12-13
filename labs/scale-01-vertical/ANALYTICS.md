# SCALE-01C1 — Async click analytics

Status: CANDIDATE / NOT RUN. The preceding SCALE-01B runner output reports PASS at 630cfcb6 (276 assertions, 8000 deterministic parallel reads, six crash/reopen scenarios); archive not independently inspected. C1 is the first half of V3 analytics. DURABLE append-before-ack, replay and idempotent downstream aggregation are C2, not implemented here.

## Reused knowledge

[Lab 23c2 timed batch queue](../23c2-timed-batch/lab.flush.queue.pas), [record contract](../23c2-timed-batch/lab.flush.contracts.pas), [Lab 24 cross-thread ownership](../24-memory-allocators/README.md), [KB concurrency](https://github.com/slapshot/software-engineering-knowledge/blob/dev/mormot2-mapping/concurrency/execution.md). At mORMot2 pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff, TSynQueue.Push copies RTTI-managed values with ItemCopyFrom; InternalPop uses ItemMoveTo. [Upstream](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.threads.pas). Do not use Move on managed records; code is an immutable RawUtf8 value, not a borrowed pointer. Empty destination before Pop, clear batch records after commit, join before freeing.

## Contract

- OFF remains default. Optional ASYNC mode only on persistent catalog fixtures; click DB must be separate, owned and local. No production network, no external broker.
- After valid link resolution, admission copies one click record with Seq, Occurred UTC seconds, AdmittedUs monotonic and Code. Return 302 only on accepted admission, header X-Scale-Click-Id = run_id:seq. Full/failed/closed buffer returns 503 without Location or click ID. Invalid/missing link creates no event. 302 means RAM admission, not durable commit or delivery to client.
- Single external gate makes capacity check + TSynQueue.Push + accounting atomic. Pending = queued + in-flight; decrement only after successful batch commit. Bounded capacity 1..65536. Physical allocation of TSynQueue may exceed logical cap; no claim exact bytes or lock-free queue.
- One worker, TSynQueue FIFO and manual-reset event; recheck predicate under gate on wake. Batch at most 128, absolute deadline first admission +5ms; available backlog may fill batch even after deadline, never renew the wait. No disk IO or blocking wait while admission gate is held.
- Separate SQLite WAL/FULL, one owner, prepared statement reused within transaction. Startup reserves durable run namespace via AUTOINCREMENT, sequence within run; PK(run_id,seq). No reused namespace on reopen of same database. Not a globally unique ID across databases/replicas. Raw committed events are retained (unbounded disk growth in this bounded experiment); no external sink, retention, journal deletion, replay, deduplication claim or exactly-once semantics.
- Worker errors fail admission/readiness; stop and join after listeners, drain accepted records when healthy. Failed batch may have uncertain commit outcome; no blind retry. Unconfirmed means not confirmed by worker; not proof of data loss. Accepted = committed + pending + unconfirmed at stable boundaries. Rejected counts refused admission, not all HTTP errors. On SIGKILL RAM pending may disappear; DB oracle checks stored IDs are a subset of observed 302s in controlled lossless HTTP fixture, not a durability guarantee. Persistent but unacknowledged events are possible with real client failures.
- Link catalog locking strategy unchanged. Click DB separate from link DB, no cross-DB atomic transaction needed for this observational event. No auth, rate limit, or production analytics.

## Qualification

Native: bounded record transfer with managed strings, FIFO and in-flight capacity, closed admission, exact accounting, drain and SQL payload, injected rollback and failed worker, restart namespace. Wire: baseline A/B checks plus four producers, 400 requests graceful, 400 before SIGKILL, 80 after reopen; exact 302 IDs vs independent SQLite on graceful/drain; crash subset and previous committed preservation, new namespace; 503 checked without redirect; native deterministic overload, HTTP overload not required to happen on every run. Separate debug RTL HeapTrc, RTL/SERVER release. Archive SCALE-01C1-*.tar.xz and checksum. No performance campaign here.

Run `python3 scripts/qualify-scale-01.py --profile analytics`. C2 must implement bounded durable append/group commit and replay with idempotent sink separately, test process crashes before/after ACK and reconciliation. C1 does not meet full V3.

## C2 extension

The ASYNC contract above is unchanged. C1 operator output reports PASS. See [DURABLE.md](DURABLE.md) for the new candidate; no automatic equivalence between ASYNC and DURABLE.

## Qualification update — 13 December 2026

See [verified SCALE-01C2 evidence](../../docs/evidence/2026-12-13-scale-01c2.md). C2 executed the relevant local regressions and durable crash/replay checks; historical candidate statements above describe the initial proposal, not current gate status. Performance, additional storage failure cases and distribution remain open.
