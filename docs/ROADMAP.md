# Roadmap

## HTTP baseline for scaling

HTTP-BASE-01 recovered Labs 15 and 16 and qualified the shared loopback harness. Its evidence establishes the baseline for the next scaling campaign. Branch consolidation is recorded in the lab ledger. [Evidence](evidence/2026-12-13-http-base-01.md) · [Progress](../labs/15-http-benchmark/PROGRESS.md) · [Scale roadmap](research/SCALE-00.md)

MM-REQUAL-01 qualified the Lab 24 allocator comparison on Omarchy with native regressions, cross-thread ownership, fixed-set churn and separate leak controls. The Debian 13 repeat and a service-specific HTTP comparison remain open. [Evidence](evidence/2026-12-13-mm-requal-01.md) · [Gate ledger](../labs/24-memory-allocators/PROGRESS.md)

41–43: search/sort, ordered index, priority queue (candidate source, NOT RUN).

44: hash collisions/rehashing; 45: radix tree; 46: Bloom filter; 47: concurrent queue; 48: readers-writers/lock contention; 49: skip lists and balanced trees; 50: memory pools/cache locality; 51: delta compression; 52: archive formats and license-checked alternatives.

Avoid duplication of historical Labs 18–24, 30 and 31. First inspect the pinned upstream code and documentation. No third-party source import without license review. No speed claims without local release benchmarks.

## Lab 44 — MVC-App core isolation

Candidate native headless gate reusing MVC control room core. Qualify against pinned toolchain; then consider persistence adapter parity and typed events only where needed.

## SCALE-01 — local functional baseline qualified through C2

HTTP/resident catalog, concurrent read model, ASYNC and DURABLE analytics and process-crash recovery. [Verified C2 evidence](evidence/2026-12-13-scale-01c2.md). A screening/storage comparison was exploratory, not capacity. The vertical campaign was subsequently closed with no sustainable DURABLE rate qualified; see the vertical ledger. [Ledger](../labs/scale-01-vertical/PROGRESS.md).

## SCALE-02 — native replication first
SCALE-01 vertical research closed with negative durable capacity result; do not rerun D5/D5E unchanged. A source reviewed / candidate / NOT RUN; [lab and revised sequence](../labs/scale-02-horizontal/README.md). B lifecycle, C HAProxy, D read models, E HA boundaries.

SCALE-02A executed: [local functional PASS](evidence/2026-12-14-scale-02a.md), 56/56, HeapTrc zero; B1 next. No remote or HA claim.

SCALE-02B1: [lifecycle PASS, mixed paging FAIL](evidence/2026-12-15-scale-02b1.md); B1-R1 direct reproduction before transport.


SCALE-02B1-R1: direct ORM runtime on pin `18b2c462` confirms paging divergence (22/368 failures; limit 0/3 pass, 1/2 fail). Selected upstream master `4bc5260` runtime now confirms the same direct ORM paging defect: 22/368 failures; limit 0/3 pass, 1/2 fail; HeapTrc zero. Corrected isolated-worktree runner successfully linked using local ignored static support assets. [Evidence](evidence/2026-12-15-scale-02b1-r1.md). Pin and selected master both affected. The follow-up source review is recorded in [the ORM replication review](../labs/scale-02-horizontal/REPLICATION-ALGORITHM-REVIEW.md); further SCALE-02 work is deferred. No upstream patch submitted.
