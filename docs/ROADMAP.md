# Roadmap

41–43: search/sort, ordered index, priority queue (candidate source, NOT RUN).

44: hash collisions/rehashing; 45: radix tree; 46: Bloom filter; 47: concurrent queue; 48: readers-writers/lock contention; 49: skip lists and balanced trees; 50: memory pools/cache locality; 51: delta compression; 52: archive formats and license-checked alternatives.

Avoid duplication of historical Labs 18–24, 30 and 31. First inspect the pinned upstream code and documentation. No third-party source import without license review. No speed claims without local release benchmarks.

## Lab 44 — MVC-App core isolation

Candidate native headless gate reusing MVC control room core. Qualify against pinned toolchain; then consider persistence adapter parity and typed events only where needed.

## Lab 54 — Native testing and Python replacement

[Qualification roadmap](research/lab-54-native-testing.md). Candidate 54A first; filesystem, CLI and wire migration before concurrency and performance research. Lab 53 is reserved for RESTMemory.
