# SCALE-01 — Ledger

Status: SCALE-01A local functional and fixed-key screening PASS, verified archive. [Evidence](../../docs/evidence/2026-12-13-scale-01a.md). Tested source 45861e150292d826d0f8533d9f2c1b9fd60b0b9e. The matched storage comparison also passed functional and response checks; performance is exploratory with operator-reported concurrent desktop CPU load. [Compare evidence](../../docs/evidence/2026-12-13-scale-01a-compare.md).

| Gate | State | Evidence |
|---|---|---|
| V1 source audit and HTTP composition | LOCAL PASS, partial gate | Lab 13 pattern, upstream reuseport and option source reviewed at 18b2c462; release RTL/SERVER build profiles; Lab 22 recovery remains open |
| V2 resident and indexed SQLite lookup | LOCAL FUNCTIONAL PASS | 186 assertions, HeapTrc zero, wire parity; 12 exploratory storage trials completed |
| V3 authoritative links and restart | LOCAL FUNCTIONAL PASS, remaining scope open | Link recovery, concurrent read model, ASYNC and DURABLE process-crash/replay qualified locally; link writer queue and retention remain open |
| V4 benchmark | LOCAL SCREEN PASS / capacity open | 18 screening + 12 storage trials, 147,458,531 measured correct responses across serial runs; no controlled capacity or VM qualification |

Next: SCALE-01D controlled capacity engineering. Preserve qualified baselines; compare OFF/ASYNC/DURABLE with explicit acknowledgement semantics, uniform/skewed keys, mixed writes, backlog, latency, CPU and memory. Repeat finalists on isolated host with independent generator; operator reported concurrent desktop CPU load in exploratory compare. Retention, disk-full and link writer queue remain open. No dev/main merge.

Source references at prior qualified pin: [TFB raw](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/ex/techempower-bench/raw.pas), [IKeyValue](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.collections.pas), [TSqlDataBase / TSqlRequest](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/db/mormot.db.raw.sqlite3.pas), [HTTP request context](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.http.pas). Reused API patterns from Labs 13, 23b/23b2, 30/30B; no third-party code import.

## SCALE-01B — concurrent resident read model (historical candidate contract)

[Contract and protocol](CONCURRENCY.md). Keep critical as default; optional RW candidate uses a writer gate across SQL and native TRWLightLock only around index operations/publication. Native tests include failure after commit before publish, exact hit accounting, and recovery. Runner `--profile concurrency` is functional; `--profile lock-screen` is optional exploratory A/B. No allocator or product policy change. No performance ranking or contention claim.

## SCALE-01B execution reported

Operator runner summary at 630cfcb68b9acec7ddfd5e2da052b78b6e1886e1: exit 0, 3 builds, 276/276 assertions, HeapTrc gate, 8000 deterministic concurrent reads, six crash-after-ack/reopen and independent SQL scenarios. Archive SCALE-01B-concurrency-20261213T181230Z-rkxwgvjd.tar.xz, reported SHA256 923e9c3488dabddbc7d46ae4cfb9c6507a448a1c081dbe0baa0ac42e84a6ae35; independent archive review deferred. No lock benchmark or production choice.

## SCALE-01C1 — historical candidate contract

[Analytics contract](ANALYTICS.md): ASYNC RAM admission, managed record FIFO, bound including in-flight, worker batches and separate SQLite WAL/FULL. Native rollback/drain/ownership and independent HTTP/SQL oracle. OFF remains default. Run `python3 scripts/qualify-scale-01.py --profile analytics`. DURABLE, replay, sink idempotency and capacity remain open. No product changes.

## SCALE-01C1 execution reported

Operator output d0f62e81adf8371f0e6cc7e254f14b12f5475736: three builds, 507/507 native assertions, 1760 HTTP analytics attempts, independent SQL PASS both allocators. Graceful and reopened drain exact. Crash RTL 192/192 persisted; SERVER 164/193 persisted, 29 absent (permitted ASYNC loss). Peak pending 32. Archive SCALE-01C1-analytics-20261213T183219Z-koq9hngh.tar.xz, reported SHA256 c76227dfca1dc7dd19f4fd46041da974a6d9ee12e6fefbccc4ef7e10f9ae0152. Independent archive review deferred. No allocator performance inference.

## SCALE-01C2 — VERIFIED local functional PASS

[Durable contract](DURABLE.md): append WAL/FULL, FIFO durable watermark, transactional idempotent application/removal, startup replay, explicit before/after-ACK process crash windows. Run `python3 scripts/qualify-scale-01.py --profile durable`. OFF/ASYNC preserved; no performance or distributed qualification.


Independent review: source 71ac6cf6997feae08480efcd1f4fc471c65614a7, archive SHA256 recomputed `8cbdaad960b10ae183b0edf53684b0c4799d95cde511d14100eb7b7e416f6da3`. 579/579 assertions, 10265/10265 debug allocations freed. Both allocators: 400/400 acknowledged events survive ordinary crash; four controlled pre/post-ACK crash windows pass, archived SQLite sink and journal reconciled. [Evidence](../../docs/evidence/2026-12-13-scale-01c2.md). Capacity NOT RUN; no power-loss or storage-loss claim. Earlier B/C1 archives not independently inspected, but regression coverage executed and verified in C2.

## Documentation closure — 13 December 2026

Technical KB and book draft synchronized with A–C2, including exploratory limits and process-crash scope. Cross-repository documentation closure is now required in AGENTS.md. No raw evidence published. Next: SCALE-01D; no new tests or product changes in this documentation commit.


## SCALE-01D1 — Observability candidate / NOT RUN

[Contract](OBSERVABILITY.md) / [IT](OBSERVABILITY.it.md). Per-run watermark, wait outcomes and timing aggregates, batch maximum, procfs I/O and independent bounded telemetry gate: `python3 scripts/qualify-scale-01.py --profile observability`. Existing C2 semantics and polling control retained. Capacity, lock timing, isolated recovery and D2–D5 remain NOT RUN. KB and advanced-volume evidence update pending execution.


D1 verified local functional PASS at 1928f80: [evidence](../../docs/evidence/2026-12-13-scale-01d1.md). 624/624, zero HeapTrc outstanding, six telemetry trials, recovered archive independently checked. No capacity qualification. Archive publication fix candidate, D2 next. KB and manuscript follow-up tracked separately.


## SCALE-01D2 — Capacity screening candidate / NOT RUN

[Protocol](CAPACITY-SCREEN.md) / [IT](CAPACITY-SCREEN.it.md). 12 serial fixed-key closed-loop cells, overload-aware oracle, telemetry and aggregate SQL drain checks; no new Pascal logic. `python3 scripts/qualify-scale-01.py --profile capacity-screen --client-threads 2`. No capacity qualification. D1 evidence retained; KB and manuscript D2 evidence updates pending execution.


D2 independently reviewed SCREEN COMPLETE / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d2.md). 12 cells, 624/624, zero semantic/transport errors, 8 DBs checked, archive publication succeeded. D3 pool size hypothesis before waiter changes.


## SCALE-01D3A — HTTP pool engineering candidate / NOT RUN

[Protocol](POOL-SCREEN.md) / [IT](POOL-SCREEN.it.md). Eight matched DURABLE RTL cells, pool 4/8/16/32 at 64/256 connections, D2 oracle reused. CLI guard extended only for single-listener async DURABLE; waiter unchanged. `python3 scripts/qualify-scale-01.py --profile pool-screen --client-threads 2`. No capacity qualification. KB and manuscript evidence follow-up pending execution.


D3A independently reviewed SCREEN COMPLETE / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d3a.md). Eight cells, 624/624, HeapTrc zero, eight DBs checked, 4511 durable 302/s best observed. Batch maxima match expected slots. D3B next, no SLO/capacity claim.


## SCALE-01D3B — Durable notification candidate / NOT RUN

[Contract](WAIT-SCREEN.md) / [IT](WAIT-SCREEN.it.md). Optional private per-wait TEvent, shared predicate, native race/lifetime tests and four event crash windows; eight matched pool32 RTL cells. Poll remains default. `python3 scripts/qualify-scale-01.py --profile wait-screen --client-threads 2`. No capacity qualification. KB and manuscript evidence follow-up pending execution.


D3B independently reviewed local functional PASS and SCREEN COMPLETE / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d3b.md). 1119/1119, HeapTrc zero, 4 event crash windows and 8 screening cells, 12 DBs independently checked. Poll remains default; no isolated performance advantage. D3C next.


## SCALE-01D3C — Mixed catalog lock screening candidate / NOT RUN

[Contract](MIXED-LOCK-SCREEN.md) / [IT](MIXED-LOCK-SCREEN.it.md). Four short matched cells, RTL analytics OFF, mutable hot key and paced single writer with post-ACK oracle; no Pascal changes. RTL native and targeted critical/RW wire gates only. `python3 scripts/qualify-scale-01.py --profile mixed-lock-screen --client-threads 2`. No capacity qualification. KB and manuscript evidence follow-up pending execution.


D3C independently reviewed MIXED LOCK SCREEN COMPLETE / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d3c.md). 373/373 RTL, two targeted wire gates, four cells, six DBs checked. RW reader throughput +7.61% descriptive mean and lower p99 in both repetitions; retain critical default, RW D4 finalist. No Pascal changes.


## SCALE-01D3D — Deferred durable response candidate / NOT RUN

[Contract and pinned sources](DEFERRED-SCREEN.md) / [IT](DEFERRED-SCREEN.it.md). Native async HTTP handle/response API, bounded single dispatcher separate from SQLite, default blocking unchanged. Short DEBUG/RTL, live HeapTrc, targeted two crash windows and two matched short cells. `python3 scripts/qualify-scale-01.py --profile deferred-screen --client-threads 2`. No capacity qualification. KB and manuscript evidence follow-up pending execution.


D3D independently reviewed LOCAL SPIKE PASS / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d3d.md). 746/746, native/live HeapTrc zero, two RTL crash windows, exact wave and bounded probe, ten DBs checked. 6599 vs 425 durable redirects/s in one matched pair; deferred finalist D4, blocking default retained. Lifecycle and D5 gates remain open.


## SCALE-01D4A — Distributed-key workload screening candidate / NOT RUN

[Contract](DISTRIBUTION-SCREEN.md) / [IT](DISTRIBUTION-SCREEN.it.md). Four short RTL RW deferred durable cells at 50k/1M, uniform/Zipf1; deterministic sampler counters, exact independent wave per fixture, streaming SQL checks. External driver only, one release build, no historical gate repetition. `python3 scripts/qualify-scale-01.py --profile distribution-screen --client-threads 2`. No capacity qualification. KB and manuscript evidence follow-up pending execution.


D4A independently reviewed DISTRIBUTION SCREEN COMPLETE / capacity NOT QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d4a.md). Four cells, eight DBs, 256 exact wave identities, 496280 persisted events. 1M uniform 8476 durable redirects/s at ~252 MiB RSS, three measured cells meet both provisional latency thresholds. No native/crash rerun. D4B next.


## SCALE-01D4B/D5 — Mixed durable and local offered-rate candidate / NOT RUN

[Contract](VERTICAL-FINAL.md) / [IT](VERTICAL-FINAL.it.md). Four mixed D4B cells followed by adaptive local read-only D5, single RTL build and no historical regression reruns. `--profile vertical-final`; optional `--d5-full`; standalone `--profile rate-final --d5-policy <finalist>`. Local short/full duration distinguished from isolation qualification. KB and manuscript evidence follow-up pending execution.


D4B independently reviewed SCREEN COMPLETE; D5 NO LOCAL RATE QUALIFIED: [evidence](../../docs/evidence/2026-12-14-scale-01d4b-d5.md). RW finalist, four mixed cells, D5 first repeat failed SLO/client drops; all 139607 D5 IDs independently reconciled, no acknowledged loss in tested scope. Standalone D5 next, no D4B rerun.

D5 standalone runner now retries one half-rate candidate after repeat/soak failure; no D4B rerun.


## SCALE-01D5 standalone — Omarchy shop / NOT QUALIFIED

[Independent evidence](../../docs/evidence/2026-12-14-scale-01d5-rate-final-shop.md) / [IT](../../docs/evidence/2026-12-14-scale-01d5-rate-final-shop.it.md). 2k ramp passed, first 2k repeat failed on 64/40k bounded-client pre-send expiries; one half-rate 1k fallback also failed latency/drop gate. No further repeats/soak. Archive SHA256 independently verified. Both DBs integrity OK; 149347 unique observed IDs exactly reconciled, contiguous persisted sequences, zero acknowledged loss/503/uncertain waits. No sustainable rate qualified; D4B not repeated.


## SCALE-01D5E — Separate LAN generator / EXECUTED, NOT QUALIFIED

[Contract](D5E-REMOTE.md) / [IT](D5E-REMOTE.it.md). Server retains SQLite 3.54.1 alt1; remote Linux client only generates load. Optional explicit bind preserves loopback default. Adds server procfs/diskstats monitor, remote application metrics, exact observed ID-to-SQLite verifier and combined private evidence archive. No D4B or historical native gates repeated. Full-duration gate available via `--full`.


D5E LAN workload executed: [evidence](../../docs/evidence/2026-12-14-scale-01d5e-remote.md). NO REMOTE RATE QUALIFIED; 313567 exact observed identities match remote counters, SQL reconciliation pending missing server DBs. No soak. No unchanged benchmark rerun recommended.

## Research closure (2026-12-14)
Vertical research closed for now; sustainable DURABLE capacity remains unqualified. D5E archive limitation is permanent unless original artifacts are recovered; do not rerun solely to reconstruct evidence. DIRECT DURABLE is a distinct, unimplemented future experiment with a different sink/journal contract. Next [SCALE-02A](../scale-02-horizontal/README.md). No implicit promotion to PASS.
