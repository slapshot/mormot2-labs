# SCALE-01D4A — Distributed-key workload screening

Status: CANDIDATE / NOT RUN. D3D deferred response and D3C RW catalog policy are finalists, not defaults. This increment changes only the external driver and Lua oracle; no Pascal source change.

Run `python3 scripts/qualify-scale-01.py --profile distribution-screen --client-threads 2`.

## Short matrix

Four fresh fixtures: 50,000 links uniform then Zipf, 1,000,000 links Zipf then uniform. Fixed RTL, RESIDENT, RW, DURABLE deferred, polling, one listener/pool4, 64 client connections, queue4096, WAL/FULL, no TLS. 5s warmup/10s measured per cell, two client threads, local closed-loop. Uniform discrete rank 1..N; Zipf exponent 1 with log-uniform proposal and rejection correction for discrete ranks; deterministic Park-Miller per-thread seeds, warmup1701, measured2701. Record issued rank1/top100/top1000 counts, compare to theoretical fractions using broad sanity bounds (not a statistical qualification). Actual request stream length depends on achieved throughput. No fixed offered rate. CPU cost of dynamic Lua generation differs by distribution and from earlier fixed-key tests.

Before each cell, four independent keep-alive producers send 64 exact seeded distinct keys including boundaries, validate HTTP302, exact Location and unique event identity, archive ID-to-key map. After shutdown independently reconcile those IDs in SQLite. During wrk, validate status, canonical Location rank within fixture domain and ID format/range; wrk callback does not expose a connection-specific request correlation, so this is not exact per-request key matching. Preserve aggregate accounting, procfs, backlog, latency of all statuses, drain, actual generated distribution, and original logs. Check integrity of both DBs, all catalog rows exactly canonical and active, analytics payload domain, contiguous sequence, empty journal, final counters and dispatcher bounds. No individual benchmark ID history. Exact wave included in final accounting, excluded from timed throughput.

One RTL build; no rerun of native, HeapTrc, prior crash or wire campaigns on unchanged Pascal. D3D evidence remains historical; do not claim new native pass. New targeted exact wave and SQL oracle cover this workload. 60s nominal reader load; large catalog construction, validation and compression additional. Startup measured separately including fixture construction/index/listener readiness, not pure index load. One repetition per cell, no universal lock/allocator ranking or sustainable capacity claim. Evidence build/evidence/SCALE-01D4A-distribution-screen-*.tar.xz and checksum. D4B mixed mutations/controlled load and D5 finalist qualification remain open.


Executed: [verified evidence](../../docs/evidence/2026-12-14-scale-01d4a.md). Screening complete, capacity not qualified.
