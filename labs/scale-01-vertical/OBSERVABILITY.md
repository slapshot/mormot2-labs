# SCALE-01D1 — Observability baseline

Status: CANDIDATE / NOT RUN. Parent 06c1085c66a6; last qualified functional source 71ac6cf6. No change to persistence, ACK contract, lock policy, allocator, batching limits or the 1 ms polling control.

## Contract

- Existing /metrics snapshots retain admission, pending, queued, peak, batches and sink completion counters. New fields are per run; no reset at warmup boundaries. They are internal counters, not evidence of delivery.
- click_durable_seq: largest sequence confirmed by successful journal append in this run; independent of sink application. OFF has no analytics metrics.
- click_wait_confirmed, click_wait_failed, click_wait_timeout: terminal outcomes of DURABLE wait calls after successful admission. Timeout can still be followed by a commit. Not equivalent to HTTP status counts. ASYNC never waits.
- click_wait_us / click_wait_max_us: sum and maximum of elapsed monotonic microseconds per completed wait, including scheduling and polling. No histogram, no per-poll instrumentation.
- click_append_us / click_append_max_us: sum and maximum of CommitBatch elapsed microseconds (ASYNC sink transaction or DURABLE journal append).
- click_apply_us / click_apply_max_us: sum and maximum of DURABLE ReplayJournal elapsed microseconds, excluding startup replay. Transaction timings are recorded at successful batch completion, not at each individual SQL statement or fsync; interrupted/failed batches are excluded. ASYNC apply values are zero.
- click_batch_max: maximum number of events in a completed batch. Mean batch size is committed/batches for nonzero batches.
- Use existing admission lock for publication; one update per completed waiter and batch, no new lock or per-request logging. Timeout uses one additional acquisition. Timing overhead is not yet measured. Lock wait/hold instrumentation and alternative waiter are deliberately deferred to D3.

## Gate

Run `python3 scripts/qualify-scale-01.py --profile observability`. Existing debug RTL/HeapTrc, release RTL/SERVER native suites and base wire checks run first. Native deterministic batch timing aggregation and success/failure waiter accounting extend existing cases. No forced five-second timeout case in this gate.

Each release binary runs fresh loopback RESIDENT fixtures: OFF 32 redirects, ASYNC and DURABLE four producers x 100 requests, capacity 64. Independent HTTP/SQLite exact identity reconciliation after graceful drain; validate counter invariants, journal empty, no unexpected wait timeout/failure. This is a functional wave, not a benchmark. Before/after snapshots and sampled procfs RSS/HWM/PSS/threads/CPU/I/O retained; unavailable optional procfs fields stay absent. Startup-to-ready is wall time including fixture initialization and process/HTTP startup, not isolated replay time. Existing C2 crash qualification is preserved; not repeated by this gate.

Evidence directory and archive/checksum under build/evidence on success or failure. D2 will use a separate overload-aware load driver, report 302/503/semantic errors distinctly, measure drain and backlog over time, separate warmup and measurement and compare modes with identical workload and provenance. No capacity or performance ranking until executed. D3 lock/watermark alternatives, D4 workload distributions/mixed writes, D5 isolated repeated rate ramps and recovery. Storage full, retention, replay conflict and writer queue remain open.


Executed and independently reviewed: [D1 evidence](../../docs/evidence/2026-12-13-scale-01d1.md). Original status above describes candidate contract; local functional PASS, capacity NOT RUN.
