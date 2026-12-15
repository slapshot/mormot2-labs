# RESTMEMORY-UPSTREAM-01C-C4 — Refactoring and optimization study

**Status: PLANNED. No framework source changes, builds, tests or benchmarks have been executed for C4.**

## Purpose

C4 is a new, isolated candidate derived from the qualified C3 behavior. It investigates whether a careful decomposition of `TRestStorageInMemory.TrackChangesAndFlush` can expose optimization opportunities and improve maintainability without weakening the failure-recovery contract established by C1.

C3 remains frozen and is the comparison baseline. C4 must not rewrite or replace C3 in place.

## Exact provenance

- Labs branch: `feature/lab-restmemory-c4`, created from `feature/lab-restmemory-01` at `3d8096ea40324e5db1ae89ef266d1e51782d264a`.
- Labs source revision used by C3-R1: `512f0f37d4a5366a96896b997746f9db0e14fe46`.
- Official mORMot2 baseline: `80bfb37efa3dadca3d91ba789af220b55e46dc87`.
- C1 local candidate: `0b6e475c8411e7528cd336cc32c22faa8b68553d`.
- C2 local candidate: `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`.
- C3 local candidate: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`.
- C3 `mormot.orm.storage.pas` SHA-256: `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`.
- [C3-R1 evidence](2026-12-14-restmemory-upstream-01c-c3-r1.md).

C1/C2/C3 framework commits are local candidate revisions, not upstream release pins. The C3 commit object is not available from the public Labs repository. The operator's current local inventory also reported the official and C3 commit objects missing from the inspected framework checkouts. Therefore source recovery is a hard precondition.

## Gate C4-00 — source recovery and immutable baseline

1. Fetch the exact official commit from `synopse/mORMot2`; verify its SHA and parent.
2. Locate the archived C3 diff, retained worktree or exact source file. Do not reconstruct C3 from paper excerpts.
3. Verify the recovered C3 storage unit against the SHA-256 above and verify all relevant source pins.
4. Identify the exact FPC launcher, SQLite library/source ID, Labs source and scripts used by C3-R1.
5. If the exact C3 source cannot be recovered, stop and report a blocker. Do not create a guessed C3 substitute.

Create all local framework worktrees below `~/MyProjects/Dev-Projects/worktrees/`. Do not modify shared mORMot2 checkouts or the C3 baseline.

## Gate C4-01 — structural refactoring only

First produce a behavior-preserving refactor with no algorithmic optimization. Candidate responsibilities to evaluate against the actual source:

- admission and flush-state validation;
- capture of deletes, adds and updates under the storage lock;
- snapshot ownership/publication;
- transmission and per-operation result validation outside the storage lock;
- finalization and unresolved-snapshot lifecycle.

These are responsibility boundaries, not mandatory method names. Extract a helper only when it owns a distinct invariant or lifecycle phase. Avoid forwarding wrappers, unnecessary copies, repeated lock transitions and hidden changes to ownership.

Preserve, and test explicitly:

- delete-before-add/update and add-before-update batch ordering;
- multi-insert grouping;
- C1 retained snapshot and explicit resolution semantics;
- no blind retry after an uncertain acknowledgement;
- resident-object pointer lifetime and StorageLock boundaries;
- overlapping-flush exclusion, callback reentrancy and destruction/configuration behavior.

C4-01 is a control experiment: same semantics, same inputs, same tests and same benchmark harness as C3. If the refactor alone regresses behavior or materially harms performance, reject or revise it before optimization work.

## Gate C4-02 — isolated optimization hypotheses

Only after C4-01 passes, test one hypothesis per candidate commit:

1. **Dirty-row discovery:** quantify the cost of C3's first-dirty scan, especially for a single dirty row near the end of a large storage. Compare alternatives without assuming a new index is beneficial.
2. **Traversal and batching:** evaluate whether Add and Update capture can avoid redundant scans while preserving batch ordering and multi-insert behavior. Measure any temporary arrays and allocation cost.
3. **Dirty metadata:** consider maintained dirty counts/indices only after locating every mutation and clear path. Include the per-write bookkeeping overhead in the benchmark.
4. **Batch construction and lock duration:** measure constructor/allocation cost and time spent under StorageLock. Do not move work across the lock boundary without proving object lifetime and consistency.
5. **Method decomposition:** measure the effect of private helper calls and data hand-off; readability alone does not establish a performance improvement.

No speculative queue, journal, background worker, public API or product integration is part of C4.

## Qualification

Use the existing native TSynTestCase/TSynTests coverage and independent SQL oracles. Keep debug/HeapTrc and release/benchmark builds separate.

Required functional cases include clean storage, first/middle/last dirty row, sparse and dense updates, adds, deletes, delete-only flush, mixed batches, capture exceptions, pre-SQL rejection, per-operation partial failure, lost acknowledgement, concurrent writes during send, overlapping flush attempts and finalization/destruction.

Compare official, C1, C2, C3 and each accepted C4 candidate with the same toolchain and workload. Use 1k/10k/100k rows and matched execution orders. Record absolute latency, paired changes, IQR, process peak RSS, lock duration, allocations where measurable, CPU/toolchain provenance and SQL destination state. Do not pool separate sessions.

C4 is successful only if correctness and lifecycle invariants remain intact and any claimed improvement is repeatable and supported by the measurements. If no candidate beats C3 on representative workloads, retain C3; do not force an optimization.

## Scope restrictions

- No push to upstream `synopse/mORMot2`.
- No merge to Labs `dev` or `main`.
- No changes to Heartbeat or other consumers.
- No toolchain or SQLite upgrade.
- No publication of raw logs, local paths, private archives or machine-specific secrets.
- Update both progress files and add dated evidence after each completed gate. Preserve failed attempts.

