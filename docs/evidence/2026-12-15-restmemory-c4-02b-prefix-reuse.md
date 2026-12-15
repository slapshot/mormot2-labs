# RESTMEMORY-C4-02B — Reuse the clean prefix during capture

**Status: native and paired performance qualification PASS; candidate remains isolated, not merged.** Framework candidate commit: `4057ba7ec219c60e0e183d0115647e35c4698cb1` on `research/restmemory-c4-02b`.

## Hypothesis

When there are no pending deletions, `CaptureTrackedChanges` scans under one `StorageLock` to find the first record whose tracked field mask is nonzero. The records before `firstDirty` are therefore known clean, and no storage mutation can make them dirty before capture releases the lock.

The Add discovery pass already starts at `firstDirty`. The partial-Update pass and the final flag-clear pass currently restart at the beginning. Starting both at `firstDirty` avoids revisiting the proven-clean prefix twice.

When pending deletions exist, the discovery scan is skipped and `firstDirty` remains zero; all loops retain their original full-range behavior.

## Exact change

Two pointer increments were added in `CaptureTrackedChanges`:

1. Before scanning partial updates: `inc(p, firstDirty)`.
2. Before clearing tracked masks after the payload and expected outcomes have been published: `inc(p, firstDirty)`.

No new fields, collections, allocations, mutation hooks, lock boundaries, batch ordering, payload format, retry behavior, or public APIs were introduced. The candidate changes only `src/orm/mormot.orm.storage.pas`.

## Correctness argument

The clean-prefix scan and both shortened loops execute under the same storage lock. No public or internal storage mutation can alter a prefix record between discovery and the shortened loops. The deletion path uses `firstDirty=0`, so it is unchanged. Add-before-Update ordering remains unchanged. The full suffix is still examined and only captured dirty masks are cleared.

The existing Lab 53E native probes cover first/middle/last dirty records, consecutive/sparse/dense updates, mixed delete/add/update ordering, retries, reentrant callbacks, and unresolved-batch lifecycle.

## Qualification plan

- Baseline C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`.
- Candidate C4-02B: `4057ba7ec219c60e0e183d0115647e35c4698cb1`.
- Lab branch: `feature/lab-restmemory-c4-02b`; benchmark source commit `05858a54e9f58eb3ce92b327a66bb7d2e0046190`; qualification runner commit `9372e557717b30d47290924a600aa537e2ed7dc5`.
- Native gate: 13 probes, 427 assertions per build/profile; baseline and candidate; debug and benchmark builds; HeapTrc in debug. Expected total: 1,708 assertions, 52 probe executions and 26 HeapTrc reports.
- Performance gate: 1k/10k/100k rows, one warmup and 24 matched pairs per size. Six permutations balance first/middle/last order; sparse head/tail order alternates. Same FPC, SQLite, allocator and static dependencies.
- Report absolute medians, paired candidate/baseline percentage changes, inclusive IQR, direction counts and VmHWM. A sparse-tail gain is not sufficient by itself: first-dirty and dense workloads must not regress materially.

## Qualification result

The gate completed with exit 0: 1,708/1,708 native assertions passed across 52 probe executions; all 26 debug HeapTrc reports showed zero unfreed blocks. The 150 benchmark processes produced 24 matched pairs per size (1k/10k/100k), six balanced first/middle/last orders and alternating sparse head/tail order. No sample was missing or malformed.

At 100k rows, middle improved by 38.571%, last by 53.392%, and sparse tail by 40.279% paired median; all 24/24 pairs improved for each. First-dirty (-0.718%), dense (-0.427%), insert (-0.254%) and peak RSS (+0.029%) were effectively neutral. The 10k peak RSS result (+1.186%, 160 KiB) and 100k idle flush result (+4.303%, IQR crosses zero) are recorded as small/inconclusive observations. Full results: [C4-02B qualified results](2026-12-15-restmemory-c4-02b-results.md).

## Decision

The acceptance criteria are met for the native tracking/flush optimization. Keep the framework candidate isolated pending an explicit integration decision. No merge into the baseline, upstream push, pull request or product integration was performed. Broader persistence durability, crash recovery and concurrent lifecycle remain out of scope.
