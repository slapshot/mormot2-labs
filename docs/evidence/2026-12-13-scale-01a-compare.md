# SCALE-01A — storage comparison (exploratory), 13 December 2026

Functional gate PASS; performance observations exploratory, not controlled capacity qualification. Tested source [6f8a0f47](https://github.com/slapshot/mormot2-labs/commit/6f8a0f47b9b00322e86084a016dabad8babdda7a), upstream 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff, FPC 3.2.5, kernel 7.3.6-17-omarchy, 16 logical CPUs accessible, SQLite dynamic 3.54.1 alt1 (verified server log), wrk f8eb608 epoll.

Archive SCALE-01A-compare-20261213T175352Z-0o21ldqn.tar.xz, SHA256 268194f71980fd8f3b9186c24fc6d7fa21436382efd4b34e9788c5fcf56c8472 independently recomputed. Raw evidence private. Three builds, 62 assertions per profile (186/186), HeapTrc 3900 blocks allocated and freed, zero outstanding; 4800 deterministic concurrent reads, four crash-after-ack/reopen and independent SQL scenarios PASS. Binary hashes reported identical to preceding smoke. All 24 wrk logs checked for matching checked/response counts and zero transport/status/semantic errors; 12 measured log counts and latencies reconciled with CSV/JSON. 52,328,137 measured responses, 26,154,446 warmup, 78,482,583 total, serial trials (not simultaneous capacity).

## Conditions and limitations

50k synthetic links, fixed l1, no mutations or analytics during timed trials; loopback, closed-loop, 2 wrk threads, 1 async listener x4 workers, 10 s warmup / 20 s measurement; one run per cell, 64 or 256 connections. Operator reports other CPU-consuming desktop workloads running concurrently on this workstation. Their intensity, frequency/temperature and whole-host utilization were not recorded. No isolated comparison, confidence intervals, or causal attribution of small differences. The same caveat should be considered for the local screening campaign until its isolation is established. Functional correctness and archive integrity are separate from performance inference.

| Connections | Profile | MEMORY RPS / p99 ms / RSS KiB | RESIDENT RPS / p99 ms / RSS KiB | SQLITE RPS / p99 ms / RSS KiB |
|---:|---|---:|---:|---:|
| 64 | RTL | 277775 / .292 / 19572 | 273722 / .281 / 23632 | 125497 / 1.054 / 13452 |
| 64 | SERVER | 277118 / .282 / 17120 | 267489 / .329 / 21072 | 119577 / 1.121 / 12648 |
| 256 | RTL | 260486 / 1.028 / 21112 | 261330 / .984 / 25296 | 115098 / 3.735 / 14984 |
| 256 | SERVER | 267838 / .958 / 18804 | 249468 / 1.192 / 22896 | 116986 / 3.701 / 14272 |

RSS = sampled process peak, not total system memory. RESIDENT/MEMORY observed throughput ratio .931–1.003; RESIDENT/SQLITE 2.13–2.27. SERVER RSS smaller in all six matched cells; not a universal allocator or transport winner. MEMORY and RESIDENT share the same locked hash lookup; RESIDENT adds authoritative SQLite and startup rebuild, not per-request SQL. SQLITE control uses one serialized connection and prepares/executes a parameterized query per lookup. No claim about pooled/prepared-statement-cache SQLite performance, lock contention alone, disk IO latency or production capacity.

## Next decision

Keep resident read model as a candidate. Do not remove the consistency lock or introduce a new synchronization policy as a proven optimization without a matched experiment. For the next concurrent-read increment preserve baseline, qualify writer publication/ACK, reader and failure invariants, then compare alternative synchronization with identical workloads. Include uniform and skewed key distributions, mixed writes, repeat trials (at least three), record host CPU load/frequency/temperature where available, use idle/dedicated host and independent generator for capacity; report CPU/network constraints. Do not block further functional development on workstation availability. Analytics ASYNC/DURABLE, journal, bounded queue, in-flight faults, VM and sustained capacity remain unqualified.
