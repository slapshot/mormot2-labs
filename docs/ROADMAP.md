# Roadmap

41–43: search/sort, ordered index, priority queue (candidate source, NOT RUN).

44: hash collisions/rehashing; 45: radix tree; 46: Bloom filter; 47: concurrent queue; 48: readers-writers/lock contention; 49: skip lists and balanced trees; 50: memory pools/cache locality; 51: delta compression; 52: archive formats and license-checked alternatives.

Avoid duplication of historical Labs 18–24, 30 and 31. First inspect the pinned upstream code and documentation. No third-party source import without license review. No speed claims without local release benchmarks.

## Lab 44 — MVC-App core isolation

Candidate native headless gate reusing MVC control room core. Qualify against pinned toolchain; then consider persistence adapter parity and typed events only where needed.

## RESTMEMORY campaign (Lab 53)

[Audit and plan](RESTMEMORY.md): Lab 53 sources and experimental programs are online on the RESTMEMORY feature branch. C4-02B tracking/flush candidate passed native and paired performance qualification (1,708 assertions; 24 matched pairs per cardinality); broader durability, crash-recovery and integration gates remain open. Historical qualification counts above remain revision-specific.
