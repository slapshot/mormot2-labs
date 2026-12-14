# SCALE-01 — Bounded benchmark protocol

Status: planned. Same dataset, workload, protocol and revision for horizontal comparison. Record CPU topology, hypervisor/steal, affinity, vCPU, RAM, kernel, FPC flags, allocator, SQLite source ID, TLS/keepalive, storage, fsync policy, load generator/version, seed and git revisions. Prefer separate physical load-generator host; loopback is baseline only. No competing builds. Report actual resource limits and generators' saturation; no fabricated extrapolations.

## Matrix (adaptive, not Cartesian)
1. Smoke: 10k links, plain + redirect + stateful wire checks, 1 listener/worker. Fixed seed. Verify exact response status and Location independently.
2. Screening on 4 vCPU if available: plain and immutable redirect, 1x4 / 2x2 / 4x1 listeners x workers with equal total workers; compare reuseport (where supported), affinity/smoothing separately, RTL vs fpcx64mm where supported. Include sync/async baseline if recovered Lab 15 makes it cheap. 10s warmup/20s measured, 1 run per configuration. Stop unsupported combinations with reason. Compare memory and effective thread count.
3. Choose top two valid configurations; datasets 50k, 1M; uniform and deterministic hot-key/Zipf; indexed SQLite vs resident lookup on 50k; compare read-only then mixed 100:1 reads/writes. 10M optional only if resources and time permit. Test 1/2/4/8 CPU budgets when available without claiming affinity equals a separate VM. No exhaustive matrix.
4. Finalists: fixed offered-rate ramp, independent open-loop pacing with intended-start latency (or explicitly label closed-loop tool and separate results). At least 3 repeats of sustainable candidates, 15s warmup + 60s measure; 10-minute soak for selected config, optional 30–60min later. Include analytics OFF/ASYNC/DURABLE; report semantics separately. Same 4-vCPU scope and workload where feasible for comparison to reference project; never equate raw HTTP with product parity.
5. Fault checks: kill process while handling synthetic workload, restart/rebuild, interrupted batch, bounded queue full; simulate storage write failure using owned fixture or injected failure. Distinguish real power-loss durability from process crash. No destructive host operations.

## Acceptance and reporting
Correctness: zero false 404/incorrect Location for stable active mappings; acknowledged mutations visible to subsequent requests; no unexplained errors; no memory leak in native debug suite; replay/ack reconciliation with no lost acknowledged durable events in tested crash model. ASYNC reports all deliberate drops and remaining queued work. Report status counts, p50/p95/p99 (include errors separately), offered/completed RPS, CPU/core, RSS, bytes/event, disk I/O, queue high-water, backlog slope, recovery time. For screening define provisional SLO p95 <= 10.5 ms, p99 <= 25 ms, unexpected errors <= 0.1%, no growing backlog; correctness failures always fail. Use stable highest rate meeting SLO across repeats; targets 5k/20k/50k/100k RPS are milestones, never promised or required. Record uncertainty, raw local CSV/JSON and sanitized aggregate evidence. Do not publish private host names/IPs. Use best supported configuration as SCALE-02 baseline.


D2 concrete candidate: [closed-loop capacity screening protocol](CAPACITY-SCREEN.md). This is a fixed-key exploratory screen, not the offered-rate finalist gate.


D3A candidate: [HTTP pool engineering](POOL-SCREEN.md); matched local DURABLE screening before waiter changes.


D3B candidate: [matched polling/event screening](WAIT-SCREEN.md), two repetitions per connection/policy, pool32 fixed, targeted event crash regressions before load.


D3C candidate: [mixed catalog lock screen](MIXED-LOCK-SCREEN.md). Short paired screening, analytics OFF, no direct lock timing claim.


D3D candidate: [deferred response spike](DEFERRED-SCREEN.md), two 5s/10s matched cells, targeted functional gates before screening.


D4A candidate: [distributed-key screen](DISTRIBUTION-SCREEN.md). Four 5s/10s cells at 50k/1M; domain oracle during load, exact separate waves.


D4B/D5 candidate: [mixed workload and local offered-rate gate](VERTICAL-FINAL.md). Default short HOME profile, optional original full-duration protocol for D5; isolated host and broader semantics remain distinct.


D5E separate-generator gate: [remote client and server-side I/O telemetry](D5E-REMOTE.md). One qualified SQLite server host, one separate private-LAN client, intended-start accounting and offline SQL ID reconciliation. Short screen by default; `--full` for 3x60s + 600s soak. This does not claim isolated disk fsync or WAN capacity.
