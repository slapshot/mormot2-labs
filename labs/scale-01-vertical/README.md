# SCALE-01 — Vertical scaling

[Italiano](README.it.md) · [Specification](SPEC.md) · [Benchmark](BENCHMARK.md) · [Ledger](PROGRESS.md)

## SCALE-01A: local functional and screening PASS

The first increment is intentionally gated before adding analytics. It reuses the Lab 13 HTTP composition pattern, the Lab 30/30B mORMot2 dictionary and explicit ownership, and the Lab 23b/23b2 SQLite configuration and raw prepared requests. The prior HTTP and allocator campaigns remain authoritative for their own scopes.

- TScaleHttp adapts the wire contract; TScaleCatalog owns consistency, persistence and readiness; TScaleIndex owns the dictionary and managed row values.
- memory mode builds a synthetic immutable catalog; resident mode rebuilds the index from local SQLite WAL/FULL; sqlite mode uses the indexed SQL lookup on a single connection.
- A single critical section serializes catalog access and mutation. A committed upsert is published before its 204 response; any exception makes the catalog not-ready until restart. This is a conservative control baseline, not an optimal concurrent reader design or a separate single-writer queue.
- The HTTP listener(s) use the same controller and catalog; async multiple listeners use hsoReusePort, not multiple processes. Loopback only. No TLS, production authentication, or remote exposure.
- GET /health, /ready, /plain, /r/{code}, /metrics. GET /r/{code} returns 302 with exact Location for an active unexpired mapping, 404 for absent/revoked/expired, 400 for malformed codes, 503 if unavailable. POST /links accepts fixture-only ASCII tab-separated code, synthetic target, expiry in Unix seconds (0 = never), active (0/1). Upsert is 204; memory mode refuses mutation with 409. Limit 1M mappings. No redirects are followed.
- Metrics count resolved/missed lookups and successful mutations, not delivered HTTP responses or click analytics.

## Run locally

Set MORMOT_DIR to a clean official checkout, FPC_BIN to FPC 3.2.5 and optionally LAB_MORMOT_SHA. Run from the repository root:

```bash
python3 scripts/qualify-scale-01.py --profile smoke
python3 scripts/qualify-scale-01.py --profile screen --connections 64 --client-threads 2
```

Smoke builds DEBUG RTL with HeapTrc, RELEASE RTL and SERVER separately, runs native suites and independent HTTP checks, listener configurations 1x2/2x2/4x1, parallel deterministic reads, persistent mutation/revocation/expiry, crash after acknowledged write and reopen with independent SQL checks. Screening adds optional wrk with Lua response oracle, fixed key/plaintext, local closed-loop, 10s warmup/20s measured, 18 trials; no claim of saturation or uniform/Zipf capacity. If wrk is absent, screening is blocked without installation. Evidence always goes to build/evidence/SCALE-01A-*.tar.xz and .sha256. Do not run simultaneously with other workloads. The runner requires a clean committed source tree.

[Verified local screening evidence](../../docs/evidence/2026-12-13-scale-01a.md): 186 native assertions, HeapTrc zero, 95,130,394 measured correct responses. Tested source 45861e15. Historical A campaign used analytics OFF only. C1/C2 subsequently qualified local ASYNC/DURABLE; link writer queue, additional storage faults, load ramp, independent generator/VM and V4 capacity remain open. No product dependency change.

## Next control: storage lookup

`python3 scripts/qualify-scale-01.py --profile compare --connections 256 --client-threads 2` adds 12 serial matched trials for MEMORY/RESIDENT/SQLITE, RTL/SERVER, 64 and 256 connections, 1x4 async, 50k links and the same fixed key. The orchestration passed its functional and response checks. [Exploratory results](../../docs/evidence/2026-12-13-scale-01a-compare.md): concurrent desktop CPU load reported; no definitive performance ranking. It retains native/wire tests and does not change Pascal sources. No claim of actual lock contention or saturation; database paths are owned fixtures.

## SCALE-01B — functional regression included in C2

[Concurrency contract](CONCURRENCY.md). Default `critical`; optional final CLI argument `rw` for resident/memory only. Run `python3 scripts/qualify-scale-01.py --profile concurrency` first. Optional `--profile lock-screen --connections 256 --client-threads 2` after functional review. Evidence SCALE-01B-*.tar.xz and checksum. Original gate reported PASS; C2 verified regressions. Lock-performance comparison remains open. Prior SCALE-01A results belong to earlier commits.

## SCALE-01C1 — ASYNC

[Async analytics contract](ANALYTICS.md). Optional ASYNC click recording with bounded native record queue, single batch writer and independent SQLite DB. 302 acknowledges admission, not durability. `python3 scripts/qualify-scale-01.py --profile analytics` runs functional checks only. Evidence SCALE-01C1-*.tar.xz. Original gate reported PASS; C2 verified ASYNC regressions and expected process-crash loss.

## SCALE-01C2 — verified local functional PASS

[Durable journal](DURABLE.md), `python3 scripts/qualify-scale-01.py --profile durable`. C1 reported functional PASS. C2 verified: 579/579 assertions, zero HeapTrc outstanding blocks, 400/400 acknowledged events preserved per allocator after process crash, four controlled windows. [Evidence](../../docs/evidence/2026-12-13-scale-01c2.md). Capacity NOT RUN. Separate fixture schema v2; process crash model, not disk loss.


SCALE-01D1 candidate (NOT RUN): [observability contract and gate](OBSERVABILITY.md). No capacity results yet.


D1 local functional PASS, [verified recovered evidence](../../docs/evidence/2026-12-13-scale-01d1.md). Capacity NOT RUN.


D2 candidate: [capacity screening](CAPACITY-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile capacity-screen --client-threads 2`. NOT RUN.


D2 [verified screening results](../../docs/evidence/2026-12-14-scale-01d2.md); not capacity qualification.


D3A candidate (NOT RUN): [HTTP pool screening](POOL-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile pool-screen --client-threads 2`.


D3A [verified pool screening](../../docs/evidence/2026-12-14-scale-01d3a.md); not capacity qualification.


D3B candidate (NOT RUN): [watermark notification](WAIT-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile wait-screen --client-threads 2`. Poll remains default; optional final durable CLI argument `event`.


D3B [verified notification screening](../../docs/evidence/2026-12-14-scale-01d3b.md); event functional PASS, poll remains default, capacity NOT QUALIFIED.


D3C candidate (NOT RUN): [mixed catalog lock screen](MIXED-LOCK-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile mixed-lock-screen --client-threads 2`.


D3C [verified mixed lock screening](../../docs/evidence/2026-12-14-scale-01d3c.md); RW finalist, critical default, capacity not qualified.


D3D candidate (NOT RUN): [deferred HTTP response](DEFERRED-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile deferred-screen --client-threads 2`. Default blocking unchanged.


D3D [verified deferred response spike](../../docs/evidence/2026-12-14-scale-01d3d.md); local functional PASS, deferred finalist, blocking default, capacity not qualified.


D4A candidate (NOT RUN): [distributed-key screen](DISTRIBUTION-SCREEN.md), `python3 scripts/qualify-scale-01.py --profile distribution-screen --client-threads 2`.


D4A [verified distributed-key screening](../../docs/evidence/2026-12-14-scale-01d4a.md); capacity not qualified.


D4B/D5 candidate (NOT RUN): [vertical finalist gate](VERTICAL-FINAL.md), `python3 scripts/qualify-scale-01.py --profile vertical-final --client-threads 2`. Optional standalone/full D5.


[D4B/D5 HOME evidence](../../docs/evidence/2026-12-14-scale-01d4b-d5.md): D4B complete, D5 capacity NOT QUALIFIED.


D5E candidate (NOT RUN): [separate LAN generator](D5E-REMOTE.md), server-side process/storage telemetry, remote asyncio offered-rate driver and offline exact SQLite verifier. Run server launcher on the qualified SQLite host, then client script on a second private-LAN Linux host. `--full` runs 3x60s plus 600s soak.
