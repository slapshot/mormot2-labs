# Lab 54C6 — EP01-A6C healthy-path benchmark

BENCHMARK_OBSERVED in the recorded A/B scope. Frozen framework revisions bf51968f and cd41c08c. FPC 3.2.5 Linux x86_64, -O2 RTL, no HeapTrc, no injected exceptions. Separate from native correctness suites.

Two workloads: small (5 bytes per stream, shell builtins), large (8 MiB of zero bytes per stream, sequential head reads from /dev/zero). Every sample checks exact payload content and length, child exit, and no duplicate retained output. The timer includes observer creation, process startup, pipe transport, callback validation, wait and process destruction; not a microbenchmark of DoOutput. No per-callback timing. Callback counts are recorded as a diagnostic, not fixed across variants. Observer validation reads state after worker join.

Ten paired rounds, alternating A/B then B/A, with 10 small and 2 large process samples per variant per round (240 total). Two warmups per workload and variant excluded from samples. Separate executable copies and hashes. Sequential runs on an otherwise idle machine recommended. Raw samples, build provenance and CPU metadata preserved. Analyze paired round medians, overall median/p95 and variability per workload. A sustained median slowdown above 5% is an investigation trigger, not a statistically established equivalence margin. No absolute performance claim before execution; do not infer isolated callback overhead from process-level measurements.

Run: bash scripts/lab54-ep01-bench.sh <official-checkout> <candidate-checkout>. Analysis archive and checksum emitted in HOME; full raw evidence remains under ignored build/evidence/lab54. No framework/product changes.

[Qualification report](../../docs/evidence/lab54/ep01-a6c-healthy-benchmark/qualification.md): 240 samples verified; no systematic slowdown observed in the two end-to-end workloads.
