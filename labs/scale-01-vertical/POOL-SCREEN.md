# SCALE-01D3A — HTTP pool engineering

Status: CANDIDATE / NOT RUN. D2 evidence: [2026-12-14](../../docs/evidence/2026-12-14-scale-01d2.md). Test the callback-slot saturation hypothesis before changing waiter synchronization.

At upstream pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff, [Linux pool creation](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L4130-L4160) assigns one configured pool thread to atpReadPoll and the others to atpReadPending. Expected processing slots 3/7/15/31, not a measured per-thread concurrency count; the actual process thread count is sampled. D2 DURABLE batch maximum 3 and tiny backlog are consistent with blocking callbacks, but not causal proof.

## Matrix and invariants

Run `python3 scripts/qualify-scale-01.py --profile pool-screen --client-threads 2`.

Eight serial fresh fixtures, RTL only, DURABLE, 50k RESIDENT fixed l1, critical section, single async listener, pool 4/8/16/32 at 64 connections and reverse order at 256 connections. Two client threads, 10s warmup/20s measured per cell, loopback closed-loop, no TLS. Same capacity 4096, max batch 128, 5 ms deadline, 1 ms polling, WAL/FULL, same toolchain. The only Pascal change extends the CLI safety budget beyond 16 to 32 exclusively for single-listener async DURABLE; all other configurations keep the previous limit. No waiter, ACK, queue, SQL or catalog implementation change.

Reuse D2 parser, Lua oracle, procfs/backlog sampling, phase deltas, stable drain and independent aggregate SQL checks. Three builds and native/base wire regressions; no full repeat of D1/D2 or analytics crash campaign. Record configured pool and expected Linux slots alongside sampled process threads. Report throughput, p95/p99 of all statuses, 503, transport errors, backlog, batch, mean wait/append/apply, CPU and memory. No individual ID proof. Repeat baseline pool 4 for each connection count within this campaign; do not compare only with historical D2. Preserve partial evidence on failure. Four minutes nominal load; not a duration guarantee.

If batch/throughput rises with pool count, the hypothesis gains support; if flat, investigate upstream callback execution, storage and queueing. Larger pool may increase latency/CPU/RSS or expose storage saturation; do not select a production default by peak RPS alone. D3B native notification alternative and D3C lock comparison remain separate; D3D deferred-response architecture only after source review and demonstrated need. D4 workload, D5 isolated sustainable capacity pending.

Evidence: build/evidence/SCALE-01D3A-pool-screen-*.tar.xz and SHA256. No product or upstream changes.


Executed: [verified evidence](../../docs/evidence/2026-12-14-scale-01d3a.md). Screening complete, capacity not qualified.
