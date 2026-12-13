# Roadmap

## HTTP baseline for scaling

HTTP-BASE-01 recovered Labs 15 and 16 and qualified the shared loopback harness. Its evidence establishes the baseline for the next scaling campaign. Branch consolidation is recorded in the lab ledger. [Evidence](evidence/2026-12-13-http-base-01.md) · [Progress](../labs/15-http-benchmark/PROGRESS.md) · [Scale roadmap](research/SCALE-00.md)

41–43: search/sort, ordered index, priority queue (candidate source, NOT RUN).

44: hash collisions/rehashing; 45: radix tree; 46: Bloom filter; 47: concurrent queue; 48: readers-writers/lock contention; 49: skip lists and balanced trees; 50: memory pools/cache locality; 51: delta compression; 52: archive formats and license-checked alternatives.

Avoid duplication of historical Labs 18–24, 30 and 31. First inspect the pinned upstream code and documentation. No third-party source import without license review. No speed claims without local release benchmarks.

## Lab 44 — MVC-App core isolation

Candidate native headless gate reusing MVC control room core. Qualify against pinned toolchain; then consider persistence adapter parity and typed events only where needed.
