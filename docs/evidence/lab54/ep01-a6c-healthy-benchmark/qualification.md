# EP01-A6C — Healthy-path benchmark

17 December 2026. Recorded A/B benchmark validated against the supplied analysis archive. SHA-256 b80be14b5e5a120f863e8acf19a477fac785e54bffc925108b60b247f7be06d2 matches the accompanying checksum; XZ integrity verified. All 240 TSV samples match the 40 corresponding round logs, exact payload sizes, positive durations and callback counts, no duplicate keys, correct alternating order. Harness PASS. Executables and build logs are absent from this analysis archive; reported hashes and compiler flags are provenance, not independently recomputed.

Labs d0a40b292d3c417fe9f64658e7d8c89825678f6f; official bf51968f4862d197727495dcf264783830fbb0d8; candidate cd41c08c4739c78323f93633b87a573a036bd2fc. FPC 3.2.5, x86_64-linux, -O2 RTL, SQLite dynamic configuration, no HeapTrc or injected exceptions. Linux 7.3.6-17-omarchy, amd-pstate-epp, powersave governor. Ten paired rounds, alternating A/B and B/A, 100 small and 20 large samples per variant, warmups excluded.

Reported binary SHA-256:
- official: 9fbd3d624f8d3752c432e2b9d2dcb3524076636a3cbdfa64d3c004c3b2dde7b1
- candidate: 06e4c4003d8adead1e2b0aa5b06f78a93a44b29a3b4172a95a8d343752bd7027

| Metric (microseconds) | Official | Candidate | Relative change |
|---|---:|---:|---:|
| Small median | 3808.5 | 3786.5 | -0.58% |
| Small mean | 3349.74 | 3289.13 | -1.81% |
| Small p95 | 3941.1 | 3998.1 | +1.45% |
| Large median | 15926.5 | 16004 | +0.49% |
| Large mean | 14783.7 | 14820.45 | +0.25% |
| Large p95 | 16281.3 | 16387.15 | +0.65% |

P95 uses linear interpolation (inclusive). Median of the ten paired round-median changes (candidate / official - 1): small -0.79%, large +0.39%. Small round range -53.20% to +2.19%; large -16.66% to +22.57%. Variability is material; no causal attribution to governor or scheduling without additional measurements. Both median indicators are below the predeclared +5% investigation trigger. No systematic end-to-end slowdown detected in these workloads; no proof of equivalence, zero overhead or speedup. Timing includes startup, transport, validation, waiting and destruction, not isolated DoOutput cost. Benchmark samples do not increase the assertion or HeapTrc counts. Raw evidence stays private.
