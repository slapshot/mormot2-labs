# SCALE-01B — Concurrent resident reads

Status: CANDIDATE / NOT RUN. Preserve SCALE-01A source/evidence at 45861e15 / 6f8a0f47 and exploratory conditions. No production changes. Native tests and local wire gates before any performance interpretation.

## Sources reviewed

[Technical volume: concurrency](https://github.com/slapshot/software-engineering-knowledge/blob/dev/mormot2-mapping/concurrency/execution.md), [Environmental lock ordering](https://github.com/slapshot/software-engineering-knowledge/blob/dev/concurrency/environmental-native.md). Verified pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff: [TRWLightLock, writer preference and no upgrade](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.os.pas), [LockedInc64, LockedHas32, LockedSet32](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.base.pas), [IKeyValue.TryGetValue and default no-lock/no-timeout options](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.collections.pas), [TSynDictionary.Find](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.json.pas), [TDynArrayHasher.FindOrNew](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.data.pas). The default lookup has no timeout update; collision-count instrumentation is disabled in this pin. Re-audit if enabling instrumentation or changing the upstream pin. Not a general claim for arbitrary IKeyValue options.

## Invariants

- RESIDENT is application read model (dictionary mapping code to owned record slot), not TRestStorageInMemory; SQL is authoritative. MEMORY immutable; SQLITE remains the serialized control, RW option rejected there.
- Critical stays default. Candidate RW: FGate serializes writers; FRw protects the dictionary and array, count and publication. Lock order FGate -> FRw; no read-to-write upgrade. Readers never acquire FGate. Managed target copied under read lock; no borrowed row or pointer escapes. No IO, blocking callback or SQL within FRw. Index growth may extend exclusive hold, measure later.
- Mutation checks existence under read lock, releases it, commits SQLite WAL/FULL while holding only writer gate, acquires exclusive publication lock, publishes, then acknowledges. Reads overlapping an unacknowledged write may see prior or new value; reads starting after successful ACK must see new value or a later committed mutation. No external SQL writers.
- Atomic monotonic FFault latch on candidate exceptions. If publication fails, latch before exclusive unlock; no reader can observe partially published state. Existing in-flight reads can complete their previously acquired snapshot. New requests after latch return 503; health remains liveness. Reopen rebuilds from authoritative SQL; never automatically clear latch. 503 after commit has uncertain outcome, not proof of rollback.
- Atomic hit/miss increments while reader holds shared lock. Metrics takes exclusive lock only to copy snapshot, formats outside. Counter meaning = internal lookup outcomes, not HTTP delivery.
- Join all listeners before freeing catalog. Native fault flag only constructor test fixture; no wire control.
- No new library, no journal, no RESTMemory dependency.

## Qualification

Functional: native DEBUG RTL HeapTrc, RTL/SERVER release, existing regressions plus read/write policy, concurrent readers, exact accounting, injected failure after commit before publication for both policies, not-ready and restart with authoritative state. Wire: baseline smoke plus RW memory 1x4/2x2, 800 deterministic parallel lookups each, resident concurrent mutation/read and post-ack checks, expiry/revocation, SIGKILL after ACK, reopen and independent SQL oracle. No guaranteed overlap scheduling from finite tests; no MPMC writer stress or injected in-flight disk failure yet.

`python3 scripts/qualify-scale-01.py --profile concurrency`

Optional exploratory A/B: same binary, 50k RESIDENT links, fixed l1, RTL/SERVER, critical/RW, 64/256 connections, async 1x4, one run per cell, 10 s warmup / 20 s measured, existing wrk Lua response oracle. `--profile lock-screen --connections 256 --client-threads 2`. No lock wait instrumentation, no claim of causal contention or superiority. Uniform/skewed timed distributions, mixed writes, repeated trials, independent generator and isolated host are deferred to controlled qualification. Do not select production policy from single trials on busy desktop. Evidence under build/evidence/SCALE-01B-*.tar.xz + SHA256.

Decision: use TRWLightLock rather than reader-preferred TOSRWLightLock or upgrade-capable TRWLock because candidate has short reads/publication, no upgrade requirement and prefers pending writers. Keep blocking writer mutex over SQL. Not lock-free; not a new general synchronization abstraction.

## Qualification update — 13 December 2026

See [verified SCALE-01C2 evidence](../../docs/evidence/2026-12-13-scale-01c2.md). C2 executed the relevant local regressions and durable crash/replay checks; historical candidate statements above describe the initial proposal, not current gate status. Performance, additional storage failure cases and distribution remain open.
