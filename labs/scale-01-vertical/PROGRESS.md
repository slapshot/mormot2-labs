# SCALE-01 — Ledger

Status: SCALE-01A local functional and fixed-key screening PASS, verified archive. [Evidence](../../docs/evidence/2026-12-13-scale-01a.md). Tested source 45861e150292d826d0f8533d9f2c1b9fd60b0b9e. The matched storage comparison also passed functional and response checks; performance is exploratory with operator-reported concurrent desktop CPU load. [Compare evidence](../../docs/evidence/2026-12-13-scale-01a-compare.md).

| Gate | State | Evidence |
|---|---|---|
| V1 source audit and HTTP composition | LOCAL PASS, partial gate | Lab 13 pattern, upstream reuseport and option source reviewed at 18b2c462; release RTL/SERVER build profiles; Lab 22 recovery remains open |
| V2 resident and indexed SQLite lookup | LOCAL FUNCTIONAL PASS | 186 assertions, HeapTrc zero, wire parity; 12 exploratory storage trials completed |
| V3 authoritative links and restart | LINK RECOVERY PASS / analytics open | WAL/FULL, autocommit upsert and publication, fail-closed, crash-after-ack oracle; no analytics journal or asynchronous writer queue |
| V4 benchmark | LOCAL SCREEN PASS / capacity open | 18 screening + 12 storage trials, 147,458,531 measured correct responses across serial runs; no controlled capacity or VM qualification |

Next: preserve the qualified baseline; implement and qualify a separate concurrent-read candidate only with explicit consistency/failure contracts. Measure contention, uniform/skewed keys and mixed writes, and repeat finalists on an isolated host. Operator reported concurrent desktop CPU activity in compare; do not treat these measurements as definitive rankings. No dev/main merge.

Source references at prior qualified pin: [TFB raw](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/ex/techempower-bench/raw.pas), [IKeyValue](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.collections.pas), [TSqlDataBase / TSqlRequest](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/db/mormot.db.raw.sqlite3.pas), [HTTP request context](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.http.pas). Reused API patterns from Labs 13, 23b/23b2, 30/30B; no third-party code import.

## SCALE-01B — concurrent resident read model (CANDIDATE / NOT RUN)

[Contract and protocol](CONCURRENCY.md). Keep critical as default; optional RW candidate uses a writer gate across SQL and native TRWLightLock only around index operations/publication. Native tests include failure after commit before publish, exact hit accounting, and recovery. Runner `--profile concurrency` is functional; `--profile lock-screen` is optional exploratory A/B. No allocator or product policy change. No performance ranking or contention claim.

## SCALE-01B execution reported

Operator runner summary at 630cfcb68b9acec7ddfd5e2da052b78b6e1886e1: exit 0, 3 builds, 276/276 assertions, HeapTrc gate, 8000 deterministic concurrent reads, six crash-after-ack/reopen and independent SQL scenarios. Archive SCALE-01B-concurrency-20261213T181230Z-rkxwgvjd.tar.xz, reported SHA256 923e9c3488dabddbc7d46ae4cfb9c6507a448a1c081dbe0baa0ac42e84a6ae35; independent archive review deferred. No lock benchmark or production choice.

## SCALE-01C1 candidate / NOT RUN

[Analytics contract](ANALYTICS.md): ASYNC RAM admission, managed record FIFO, bound including in-flight, worker batches and separate SQLite WAL/FULL. Native rollback/drain/ownership and independent HTTP/SQL oracle. OFF remains default. Run `python3 scripts/qualify-scale-01.py --profile analytics`. DURABLE, replay, sink idempotency and capacity remain open. No product changes.

## SCALE-01C1 execution reported

Operator output d0f62e81adf8371f0e6cc7e254f14b12f5475736: three builds, 507/507 native assertions, 1760 HTTP analytics attempts, independent SQL PASS both allocators. Graceful and reopened drain exact. Crash RTL 192/192 persisted; SERVER 164/193 persisted, 29 absent (permitted ASYNC loss). Peak pending 32. Archive SCALE-01C1-analytics-20261213T183219Z-koq9hngh.tar.xz, reported SHA256 c76227dfca1dc7dd19f4fd46041da974a6d9ee12e6fefbccc4ef7e10f9ae0152. Independent archive review deferred. No allocator performance inference.

## SCALE-01C2 candidate / NOT RUN

[Durable contract](DURABLE.md): append WAL/FULL, FIFO durable watermark, transactional idempotent application/removal, startup replay, explicit before/after-ACK process crash windows. Run `python3 scripts/qualify-scale-01.py --profile durable`. OFF/ASYNC preserved; no performance or distributed qualification.
