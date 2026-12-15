# RESTMEMORY-C4-03 — Unified six-way comparison

**Status: PLAN / RUNNER IN PREPARATION. No new benchmark has been executed by this gate.**

## Objective

Run one controlled campaign comparing the exact official baseline and every successive candidate:

1. Official mORMot2 baseline
2. C1 — retained snapshot and explicit resolution
3. C2 — operation-sized expected-result allocation
4. C3 — early first-dirty discovery / clean-flush path
5. C4-01 — structural extraction of capture, send/validation and completion
6. C4-02B — reuse the proven clean prefix in partial-update and clear passes

The purpose is to replace cross-session comparisons with one same-host, same-toolchain, same-source, matched six-variant experiment. No result from earlier campaigns will be pooled into this campaign.

## Immutable framework revisions

Repository: slapshot/mORMot2, branch used for the source clone: research/restmemory-c4-02b.

| Variant | Commit | Parent | storage.pas Git blob |
|---|---|---|---|
| Official | 80bfb37efa3dadca3d91ba789af220b55e46dc87 | 6289463a555345c5dd835e5d193e546c6c55d656 | e68fd81994b651cfa17a28d19fb7f5ee907b70f2 |
| C1 | 0b6e475c8411e7528cd336cc32c22faa8b68553d | Official | a3be6b4822a47cf6b6a20117a0125552072019b0 |
| C2 | 83dcba688640c8632d0f9fa082faab9ed1ce5f8e | C1 | de52aef406dc1e6ca006a54eb461497d0513a610 |
| C3 | e2b75fd6530e1cbe865f0d740ac51875595d7bd0 | C2 | 0c2fe911ec00be86a58974a050f9bae614b66fa7 |
| C4-01 | 724ad6d540561ebf7f5136f9fc1cbd7041fd6a07 | C3 | 81fad3608b057f47b2415cb866b0e97faabfad0e |
| C4-02B | 4057ba7ec219c60e0e183d0115647e35c4698cb1 | C4-01 | e997c78c39fafbdb66f9f77303f0a13a23e4b7f3 |

GitHub comparison verified that each candidate is exactly one commit after its parent and each adjacent commit changes only src/orm/mormot.orm.storage.pas. The runner must re-check the parent chain and source blob IDs before building.

## Immutable Labs source

- Repository: slapshot/mormot2-labs
- Branch containing the qualified C4-02B campaign: feature/lab-restmemory-c4-02b
- Benchmark/test source commit: 05858a54e9f58eb3ce92b327a66bb7d2e0046190
- Lab 53E main.pas Git blob: 3cee0cf50d51614224844df5231530e8c16aa1d9
- scripts/build-labs.sh Git blob: 8a47437f81f35d1ba9f09fd7200ebce2d44f3400
- Lab: 53e-restmemory-tracking
- Build entry point: scripts/build-labs.sh

The source revision includes the native probes and the flush benchmark with independent SQL oracles. The new runner and summarizer are maintained on this campaign branch, but the measured Lab source remains pinned to the commit above.

## Fixed environment

- Omarchy Linux x86-64, AMD Ryzen 9 6900HX
- FPC 3.2.5; pinned launcher and ppcx64 hashes
- Dynamic SQLite 3.54.1 alt1; exact source ID and library SHA-256 checked
- RTL memory manager for Lab benchmarks
- O2 for all six benchmark binaries
- No LAB_RESTMEMORY_C1 define in any performance binary; identical compile defines across all six variants
- Pinned static support objects; OpenSSL 4.1.1 for the official headless suite
- Sequential builds and sequential benchmark processes; no overlapping FPC/Lazarus builds
- Fresh process per sample; fresh source storage and SQLite destination per benchmark process

The runner aborts on a mismatched compiler, SQLite source ID, dependency hash, source commit, source blob, unexpected source diff or missing runtime library.

## Correctness gates

### Official mORMot2 headless suite

Build and run the same 21-group official headless suite against all six framework revisions, using the same O3 configuration, dynamic SQLite and short runtime paths. Compare group names, group-level failures, overall assertions, exit status and success terminator. Assertion totals may vary in time/concurrency-sensitive tests; zero failures and identical group inventory are required.

### Lab 53E native tracking/lifecycle probes

Run all 13 qualified probes against C1, C2, C3, C4-01 and C4-02B, in both debug/HeapTrc and optimized O2 test profiles:

- 427 assertions per variant/profile
- 5 variants × 2 profiles × 13 probes = 130 probe executions
- 4,270 expected assertions
- 65 debug HeapTrc reports, each with zero unfreed blocks

The original baseline is covered by the official headless suite and by the already documented defect reproductions. C1-specific recovery probes are not falsely applied to the pre-C1 baseline.

The performance benchmark itself runs SQL destination oracles for every variant and every measured phase.

## Unified performance design

Cardinalities: 1,000 / 10,000 / 100,000 resident records.

Workloads:
- Insert N records
- Sparse update of N/100 records at the head
- Dense update of all records
- Single dirty record at first, middle and last positions
- Sparse update of the final 1% of records
- 100 clean flushes
- Process peak RSS (VmHWM)

For each cardinality:
- One warmup block, excluded from statistics
- 24 measured matched blocks
- All six variants execute once inside each block
- 12 balanced execution orders: six cyclic rotations of the forward variant order and six cyclic rotations of the reverse order; each permutation is repeated twice
- The six first/middle/last phase orders are independently balanced using the benchmark's existing order parameter
- Sparse head/tail phase order alternates with the position order

Total: 6 variants × 3 cardinalities × 25 repetitions = **450 fresh benchmark processes**, including warmups. Every pairwise comparison therefore has 24 matched observations per cardinality.

## Reporting

The summarizer validates all 450 logs, source IDs, row counts, phase order and execution schedule. It emits:

- samples.tsv — every process and metric
- absolute-medians.tsv — absolute median by variant, size and metric
- pairwise.tsv — all 15 pairwise variant comparisons, with paired median percentage, inclusive IQR and faster/slower/equal counts
- paired-vs-official.tsv — every candidate relative to the official baseline
- paired-adjacent.tsv — incremental effect of C1, C2, C3, C4-01 and C4-02B

Negative paired percentage means lower cost/faster. Medians are computed from the 24 matched measured samples, not from warmups. IQR is descriptive, not a confidence interval. VmHWM is process peak RSS, not per-array allocation.

No percentage from an earlier campaign is multiplied, added or pooled with this run. No automatic acceptance threshold is implied: the results will determine whether C4-02B is an overall improvement, a workload-specific improvement, or not worth retaining.

## Scope and safety

- Framework commits remain immutable and are checked out detached.
- No changes to slapshot/mORMot2, upstream synopse/mORMot2, Labs dev or Labs main.
- No merge, pull request, upstream push or product integration.
- Raw logs, hostnames and absolute paths remain in the local evidence archive.
- No GitHub Actions; the repository laboratory rules require local FPC qualification.
- Run only when no other FPC/Lazarus build is active.

The campaign is not complete until the runner has actually executed on the pinned Omarchy workstation and its evidence archive and checksum have been independently inspected.
