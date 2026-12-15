# RESTMEMORY-C4-02A — Dirty-position characterization

**Status: IMPLEMENTED, NOT RUN.** No mORMot2 framework source was changed.

## Purpose

Measure the existing C3/C4 dirty-row discovery and capture path before selecting an optimization. This gate is diagnostic only; it does not introduce a new algorithm or claim a speedup.

## Workload

Lab 53E `RunFlushBenchmark` retains the original `FLUSH_BENCH` output and adds `FLUSH_POSITION_BENCH`. Every process uses a fresh in-memory source storage and SQLite destination.

For each cardinality (1,000 / 10,000 / 100,000):

1. Insert all rows and verify exact destination state.
2. Update the first 1% and verify.
3. Update all rows and verify.
4. Update one row at the first position, flush and verify every row.
5. Update one row at the middle position, flush and verify every row.
6. Update one row at the last position, flush and verify every row.
7. Update the last 1% of rows, flush and verify every row.
8. Execute 100 clean flushes and verify that destination state is unchanged.

Each SQL oracle checks exact row cardinality, IDs, labels and expected amounts; it also checks that no transaction remains active. Timed values measure the full `TrackChangesAndFlush` call, not an isolated loop or lock.

## Comparison protocol

- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`
- Labs: `8775b7ebad63546220f2cd6dacd86aa693be5992`
- FPC 3.2.5, O2, RTL memory manager, dynamic SQLite 3.54.1 alt1.
- One warmup plus 24 matched pairs per size, with 12 C3-first and 12 C4-first measured pairs.
- Report absolute medians, paired C4/C3 percentage changes and inclusive IQR, plus process `VmHWM`.

The runner is provided inline in the conversation and is intended to be created locally with a quoted Bash heredoc. It streams output to the foreground and packages local raw evidence; no downloaded script or background process is required.

## Decision rule

Review first/middle/last and sparse-head/tail behavior before choosing a candidate. If the measured differences are within run-to-run noise, do not optimize the discovery scan based on intuition. Evaluate the next isolated hypothesis only after this result. No framework change, branch merge, upstream push or product integration is authorized by this characterization.
