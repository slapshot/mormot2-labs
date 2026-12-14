# SCALE-01D3D — Deferred durable response spike

Status: CANDIDATE / NOT RUN. D3A showed the callback pool bounds durable batch size; D3B notification does not release callback slots. D3C selected RW as a finalist, not default. See earlier verified evidence. No change to production code or upstream.

## Pinned upstream evidence

mORMot2 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff:
- [THttpServerRequest.AsyncHandle contract and server reference](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.server.pas#L463-L475).
- [HTTP_ASYNCRESPONSE internal status](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.os.pas#L203).
- [request reuse and deferred state](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L8205-L8234).
- [AsyncResponse implementation](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L8535-L8588): locates handle under connection lock, waits for early response race, returns without a delivery receipt on closed/unexpected state, can raise on lock timeout. Never retry a handle; it is connection-scoped, not an exchange token.
- [upstream early-response regression](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/test/test.net.proto.pas#L2321-L2474) covers early call, multiple HTTP modes; source inspected, upstream suite not executed here.

## Design and invariants

Optional final CLI arguments poll deferred (or event deferred) enable a single async listener with DURABLE; default blocking unchanged. TScaleHttp resolves target, calls bounded TDeferredDispatcher.Submit, and returns HTTP_ASYNCRESPONSE after admission. Dispatcher owns preallocated managed record ring and a single worker thread, separate from SQLite worker. Ticket stores copied target, seq, deadline, handle and borrowed server only; never retain Ctxt or connection pointer. Dispatcher gate serializes admission+enqueue and protects pending including in-flight. Reject full/closed before click admission; ordinary engine rejection counted separately. No dispatcher gate during watermark wait or AsyncResponse; lock order dispatcher gate -> engine admission gate, never reverse. FIFO admission preserves order of seq for this adapter; no separate thread per request. Dispatcher awaits existing monotonic watermark using remaining budget from ticket admission (5s, rounded up); already visible confirmation wins final check, as D3B. 302 only after committed append, with exact target and event ID; uncertain wait gets 503 without Location/ID. DB worker never sends HTTP. No cancellation of admitted click on disconnect; admitted durable state may outlive client.

One response attempt per accepted ticket, no retry. Void AsyncResponse returning is an attempt, not proof of client receipt. Exceptions fail-close dispatcher admissions and fail graceful stop; no promise of recovery of a failed HTTP response. Pending bound equal to click capacity for this spike; ring has its own bound even after click apply frees analytics capacity. Stop closes dispatcher admission, joins dispatcher with server and DB worker alive, then destroys listeners/controller, then dispatcher and analytics. Incoming callbacks after close refuse new ticket admission. Final metrics printed after listeners join. A slow connection can block the single dispatcher; queueing and shutdown worst cases not fully qualified. No production adoption, no general pipelining/cancellation guarantee, no global delivery guarantee; source contract plus bounded local probes only.

## Short qualification

Run `python3 scripts/qualify-scale-01.py --profile deferred-screen --client-threads 2`.

Two builds DEBUG RTL and release RTL, full native suite on each (shared Pascal changed), targeted live DEBUG deferred wave with HeapTrc, keep-alive and a client that closes without reading, exact observed ID/payload oracle and at most one extra admitted disconnected event. Two RTL controlled crash windows (before/after ACK) with replay. Before-ACK fixture uses pool1, capacity1; while writer paused, verify /health remains responsive and next redirect gets immediate 503 with no ACK headers, check counters, then kill owned child and verify replay. No SERVER build or full earlier wire/load campaigns; those are historical evidence, not re-executed.

Two short screening cells RTL DURABLE blocking vs deferred, pool4, 64 connections, two wrk threads, RESIDENT 50k l1, critical, poll, queue4096, WAL/FULL, 5s warmup/10s measured per cell. Fresh DB. Compare good RPS, batch, backlog, tail, CPU/RSS and dispatcher attempts. All-status latency, aggregate ID check plus separate exact controlled wave. 30s nominal load excluding setup/gates/archive. No causal speedup or sustainable capacity conclusion from one pair. If deferred fails, do not switch default; inspect source and targeted evidence. D4/D5 and further disconnect/shutdown/fault/allocator qualification pending. Evidence build/evidence/SCALE-01D3D-deferred-screen-*.tar.xz and checksum.


Executed: [verified evidence](../../docs/evidence/2026-12-14-scale-01d3d.md). Local spike PASS, capacity not qualified. Deferred D4 finalist, blocking default retained.
