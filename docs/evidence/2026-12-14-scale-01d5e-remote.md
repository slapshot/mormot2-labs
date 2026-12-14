# SCALE-01D5E — Separate LAN generator, capacity not qualified

2026-12-14, full-duration profile requested; Debian 13 client Python 3.13.5, 4 logical CPUs, separate Omarchy server, 1M RESIDENT Zipf1 RTL/RW DURABLE deferred/POLL, pool4, 64 client connections, bounded queue256, 25ms pre-send budget. Client archive run-20261214-firewall-fixed-2.tar.xz SHA256 fd3c7dc74b5cf8c3308e9e2a96801598aafc2c4af1144a69742a83a7fafd4488; server monitor archive SCALE-01D5E-server-20261214T094621Z.tar.xz SHA256 033359cd8253e82177ba1c9a22708f63512d2df48d000d48cbd31ce776817539; both independently recomputed and matched. Server archive contains only server-monitor.json: no server manifest, final log or SQLite DBs. Exact SQL reconciliation and source provenance of executed binary are not independently established for this run. Previous local persistence evidence remains separate.

| Phase | Correct / offered | p95/p99 ms | Mean append/apply ms |
|---|---:|---|---|
|2k warm|10000/10000|7.9/8.4|1.189/1.218|
|2k ramp|20000/20000|8.0/8.7|1.239/1.251|
|4k warm|19581/20000|8.0/8.9|1.313/1.261|
|4k ramp|39938/40000|7.9/8.9|1.210/1.234|
|2k repeat warm|29859/30000|39.0/48.7|2.769/2.524|
|2k repeat|119317/120000|34.1/45.2|2.542/2.676|
|1k fallback warm|14940/15000|33.0/45.7|4.167/4.154|
|1k fallback repeat|59932/60000|35.6/46.7|2.143/2.131|

315000 offered over 180 nominal seconds; 313567 correct observed 302, 1270 expired before send and 163 queue drops. No transport/semantic/protocol/503/scheduler drops reported. Independently parsed all eight TSVs: 313567 unique contiguous seq1..313567, ranks in domain. All phase metrics deltas match observed counts. Last remote metrics click_accepted/committed/durable_seq/wait_confirmed/deferred_attempt_302=313567; pending/uncertain/failure/rejections zero; 25194 batches, max64, click peak128/deferred64. This is HTTP and remote counter reconciliation, not independent DB verification. Cumulative append/apply/wait maxima 116.578/128.022/147.643ms. Mean append/apply derived from completed batch counter deltas. Dispatcher WaitDurable metric does not cover entire ticket lifetime. Client scheduler p99 1.1ms; CPU 22.12s total, max RSS28720KiB; client CPU not obviously saturated, no per-vCPU steal measurement. Server monitor 429 samples, ~214s, no errors, max 262344KiB RSS, 9 threads, ~33.34 CPU seconds, process write_bytes delta ~4.43GiB. System-wide nvme1n1 busy metric ~89% in one 20s window; no isolated fsync or storage root-cause attribution, no synchronized exact phase timestamps.

2k ramp PASS, 4k FAIL, first 2k and 1k repeat FAIL, no other repeats or soak. Remote separation did not eliminate variability. NO REMOTE RATE QUALIFIED. Do not retry unchanged workload to chase PASS. Source inspection at 0858d7d: same TClickWorker calls CommitBatch then ConfirmDurable then ReplayJournal before next batch, two transactions on same local DB in durable mode. Direct-to-final durable batch is a possible distinct contract if no separate sink semantics are required; not implemented or qualified. Preserve WAL/FULL and original gate. Recommend close vertical research with negative capacity result recorded, keep D5 qualification open; retrieve original server log/DBs if available without rerun. SCALE-02 separate.