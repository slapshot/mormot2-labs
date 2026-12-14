# SCALE-01D2 — Closed-loop capacity screening

Status: CANDIDATE / NOT RUN. D1 native source is unchanged. Functional baseline 1928f80; verified evidence at 21ee545. No new Pascal logic, dependencies or allocator policy. Reuse existing debug/release build and native/base wire gates; do not repeat D1 or C2 crash campaigns.

## Matrix

Run `python3 scripts/qualify-scale-01.py --profile capacity-screen --client-threads 2`. 12 serial trials, fresh fixture for each; 50k RESIDENT links, fixed l1, critical lock, 1 async listener x 4 configured workers, OFF/ASYNC/DURABLE, RTL/SERVER, 64/256 connections, two client threads by default. Capacity 4096 (fixed across analytics cells; D1 used 64, so not an A/B against D1). Batch max 128, deadline 5 ms, SQLite WAL/FULL, original polling 1 ms. 10s warmup and 20s measurement with separate wrk invocations and drain/stability checks, rotate mode/profile order. No TLS, loopback only, no redirect following. Minimum free disk 2 GiB before each cell is a safety preflight, not a physical quota. Keep raw databases local. --connections is a legacy argument and does not change this fixed matrix.

## Oracle and accounting

- Lua checks exact Location, valid run 1 positive seq for analytics 302, absent ID in OFF, no ID or Location in analytics 503. All other statuses/headers are semantic errors, including 503 in OFF. wrk status errors must equal valid 503; see [wrk response handling](https://github.com/wg/wrk/blob/master/src/wrk.c). Transport errors are recorded separately and invalidate clean comparisons, not silently counted as 503. Parser includes positive and negative fixture self-checks.
- Correct RPS counts 302 only; completed RPS includes valid 503. 503 does not prove a refused admission (DURABLE confirmation may time out); final counters report rejected and uncertain waits separately. p50/p95/p99 are wrk latency of all completed responses, including 503, not conditional 302 latency or intended-start latency. Closed-loop load is not an independently specified offered rate.
- Driver exit may leave requests outstanding. Drain waits for zero pending and stable metrics across consecutive samples; not a hard phase barrier. Warmup and measured driver summaries are distinct, while internal counter deltas may include boundary completions. High-water and maxima are cumulative per run. Mean wait includes terminal waits (confirmed/failed/timeout); do not interpret as successful wait latency when uncertain outcomes occur.
- After server shutdown, streaming SQL aggregate checks integrity, run namespace, fixed payload, count, contiguous seq range (PK uniqueness), empty durable journal and equality of accepted/committed counts. Validate observed maximum ID within range and observed 302 <= server confirmations, 503 <= admission rejections plus uncertain waits. Report unobserved completions; no per-response uniqueness/equality proof or crash durability requalification.
- Capture sampled CPU, RSS/HWM/PSS, threads, I/O, raw backlog series, metric sample failures, batch/transaction/wait deltas and drain-to-stable elapsed. Sampling overhead and local load generator contention remain. Drain is not recovery time. No latency-by-status yet. No sustained offered-rate SLO qualification; report threshold observation for all-response latency only.

Evidence: build/evidence/SCALE-01D2-capacity-screen-*.tar.xz and checksum, raw report directory retained. Partial rows and logs remain on failure. Archive staging fix from D1 is exercised here. D3 alternative waiter/lock, D4 workload, D5 independent generator and isolated repetitions remain pending; no product policy changes.


Executed: [verified evidence](../../docs/evidence/2026-12-14-scale-01d2.md). Screening complete, capacity not qualified.
