# Reliable Change Tracking in mORMot2

**Correctness, failure recovery and performance trade-offs**

Antonio Sanguigni · 14 December 2026 · Research note v0.1 (pre-publication draft)

## 1. Problem and proposed contract

The mORMot2 ORM supports in-memory storage with tracked changes that can be flushed to an associated persistence engine. This note investigates the error path of `TRestStorageInMemory.TrackChangesAndFlush`, following the upstream fixes for three independently reported ORM issues (A, B and D). Thanks to Arnaud Bouchez for the upstream fixes and regression tests in commit `80bfb37ef`.

The official implementation clears the deletion queue and dirty field masks while constructing a batch, before its outcome is known. It subsequently calls the `BatchSend` overload that discards individual results. The documented batch contract distinguishes communication success (HTTP 200) from successful execution of every statement. The flush contract, in contrast, states that `True` means changes have been pushed or there is nothing to do.

| Reproduced condition | Observed on official baseline |
|---|---|
| Rejection before SQL execution | The next flush returns True, sends nothing; destination retains the old rows. |
| Real SQLite trigger rejects one statement | Batch status 200; DELETE result 200, UPDATE result 404. Flush returns True, and retry sends nothing. |
| Acknowledgement lost after execution | The sender cannot infer whether the batch was applied merely from transport failure. |

A rollback-on-error option is not a universal remedy: the observed rollback applies to the active transaction chunk, so earlier committed chunks may remain applied.

### C1: a conservative, in-process recovery candidate

C1 captures an owned serialized batch and expected per-operation results before clearing captured dirty work. It sends a separate writable copy outside the storage lock, checks aggregate status, result count and individual outcomes, and retains the snapshot if completion is uncertain. New changes tracked during sending remain separate.

After an uncertain outcome, subsequent flushes fail closed until the caller explicitly resolves the generation token. `TrackChangesUnresolved` supplies an independent copy; `TrackChangesResolve` authorizes replay only after verifying that none of the effects applied, or discards the snapshot after verification/reconciliation of all captured effects. This is a proposed API, not an accepted upstream contract. No automatic replay of ambiguous batches is claimed.

<!-- PAGEBREAK -->
## 2. Functional qualification

The current campaign uses the official upstream commit as baseline, and a single-unit local C1 port as candidate. The existing native Pascal test suites and independent SQL assertions were reused. Debug and release (-O2) builds use the same toolchain and SQLite binary. The original qualification branch and its historical results remain separate from this campaign.

| Gate | Native assertions | Executions | HeapTrc zero-block reports |
|---|---:|---:|---:|
| R1B: baseline reproduction (debug + release) | 112 pass / 12 expected failures | 10 | 5 |
| R3A: C1 port (debug) | 270 / 270 pass | 8 | 8 |
| R4A: common, B and C1 regression (debug + release) | 510 / 510 pass | 24 | 6 |

All three gate archives have exit code 0. The expected failures in R1B are evidence of the original defect, not passing correctness assertions. R4A includes tests of both the official baseline and C1; counts are assertion executions, not counts of unique tests. HeapTrc results indicate no residual tracked blocks in the observed debug executions, not proof of global absence of memory leaks.

| C1-specific contract (each profile) | Assertions passed |
|---|---:|
| Blocked/uncertain batch | 21 / 21 |
| Explicit verified resolution | 33 / 33 |
| Concurrent tracking and repeated rejection | 58 / 58 |
| Capture rejection and exception | 34 / 34 |
| Total | 146 / 146 |

Tests cover ordinary tracking, last-row and complete deletion, delete-only rejection, direct and engine dirty-mask updates, pre-execution failures, partial SQL execution, lost acknowledgements, explicit resolution, capture errors and concurrent changes during sending. SQL checks compare destination cardinality, IDs and values rather than trusting a boolean return alone.

### Test environment

AMD Ryzen 9 6900HX (8 cores / 16 threads), Omarchy Linux x86-64, Free Pascal 3.2.5, RTL memory manager, SQLite 3.54.1 dynamically linked (alt1 source ID), mORMot2 2.4.18740. Static dependency package and relevant object hashes were verified. R1 initially stopped at linking because a new Git worktree did not include ignored native objects; R1B provisioned the checksum-matched package and repeated the gate. No framework source change was needed for that fix.

<!-- PAGEBREAK -->
## 3. Nominal-path performance

R4B reused the qualified release binaries. At each of 1,000, 10,000 and 100,000 resident records, 20 measured pairs plus one warmup pair ran sequentially in fresh processes, alternating A/B and B/A. All 126 executions completed, including six warmups. Native SQL oracles checked the exact destination rows and values and the absence of an active transaction. The target was SQLite in memory; no disk or network durability cost was included.

### 100,000 resident records

| Metric | Official median | C1 median | Delta of medians | Paired median overhead |
|---|---:|---:|---:|---:|
| Insert 100k | 50.786 ms | 53.961 ms | +3.175 ms | +6.10% |
| Sparse update 1k | 2.526 ms | 2.993 ms | +0.468 ms | +18.52% |
| Dense update 100k | 78.395 ms | 80.077 ms | +1.682 ms | +1.42% |
| 100 idle flushes | 50.909 ms | 58.225 ms | +7.317 ms | +13.53% |
| Peak process RSS (VmHWM) | 35.33 MiB | 40.01 MiB | +4.68 MiB | +13.33% |

Paired overhead is the median of 100 × (C1/official − 1) for the 20 matched repetitions, not the ratio of the two medians. The paired interquartile intervals at 100k are +3.24 to +7.87% (insert), +16.48 to +23.21% (sparse), −0.57 to +3.08% (dense), −11.50 to +25.85% (idle) and +13.16 to +13.62% (memory).

### Scale sensitivity (paired median overhead)

| Metric | 1k records | 10k records | 100k records |
|---|---:|---:|---:|
| Insert | +2.83% | +5.33% | +6.10% |
| Sparse update | +4.65% | +10.20% | +18.52% |
| Dense update | −0.80% | −0.51% | +1.42% |
| Idle flush ×100 | +10.44% | +3.04% | +13.53% |
| Peak RSS | −0.02% | +4.03% | +13.33% |

C1 retains approximately 1.85 million inserted rows/s and 1.25 million densely updated rows/s at 100k, calculated from median flush latency, not end-to-end HTTP throughput. Sparse overhead and process memory are the clearest optimization targets. CPU boost was enabled, governor powersave, and observed Tctl rose from 54.5 to 79 °C. Idle latency is noisy; minor negative changes do not demonstrate a speedup. The earlier five-pair experiment on a different baseline yielded +4.64%, +13.46%, +3.46%, +11.06% and +14.27% respectively at 100k; the new experiment is consistent in overall pattern, not a pooled statistical sample.

<!-- PAGEBREAK -->
## 4. Next experiment and reproducibility

### C2: optimization hypothesis, not a measured result

C1 allocates the expected-result array up front for all resident rows plus pending deletions. The initial storage for 100,000 64-bit entries is approximately 781 KiB even when only a few records are dirty; at one million entries it is 7.63 MiB. This may contribute to the observed overhead, but does not explain the complete 4.68 MiB RSS difference by itself.

The next candidate (C2) will allocate that array on demand, use geometrically growing capacity capped at the maximum possible operation count, and trim it to the captured count before publishing the snapshot. No change to snapshot ownership, failure semantics, ordering, locking or resolution API is intended. Zero-change flushes should allocate no expected-result entries. Dense workloads could regress because of reallocations; this must be measured, not assumed away. First reproduce the C1 functional gates, then compare official, C1 and C2 using balanced execution order and the same benchmark. Additional experiments will isolate sparse and idle behavior at larger cardinalities, concurrent writers, and failed snapshots.

### Limits and open questions

C1 is a research candidate, not a production or upstream endorsement. This is in-process retention, not crash-durable recovery or exactly-once delivery. A blocked batch requires external verification or reconciliation. Callback reentrancy, configuration/lifecycle behavior, allocation failure coverage, backend-specific result semantics, multi-producer stress, disk WAL and real network tests still need review. Performance results come from one workstation; the Lab has conditional compilation for C1-specific tests, while the timed benchmark path is common.

### Reproducibility pins

Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`

C1 (local candidate): `0b6e475c8411e7528cd336cc32c22faa8b68553d`

Labs: `512f0f37d4a5366a96896b997746f9db0e14fe46`

- Upstream source and commit: https://github.com/synopse/mORMot2/commit/80bfb37efa3dadca3d91ba789af220b55e46dc87
- Batch contract: `src/orm/mormot.orm.core.pas`, lines 1120–1144; overload implementation: `src/orm/mormot.orm.rest.pas`, lines 2444–2478.
- Reproducer: `slapshot/mormot2-labs`, branch `feature/lab-restmemory-01`, Lab `53e-restmemory-tracking`; benchmark `flush-bench` with 1000, 10000 or 100000 rows. The C1 port is recorded in R3A `candidate.patch` (local evidence).

Evidence SHA-256 (archives retained by the author; not yet public):

- R1B: `5d3f0da5e10fda4e3539a7146e7112938886e815aba4782ee10eebda592c1681`
- R3A: `1a71982d5954fb53fca65ef0a64ac65af148f45be08e1c35a901af3bce9ed287`
- R4A: `da10ff947eee23fad5d1ab05226dba6ae2e9d788e9e9caee662d569cff46692d`
- R4B: `094d775edc5502161d576487e7fc4efb5bc50e1acc41136f59c990172d83c5e2`

All four archives' checksums were independently rechecked; R4B medians and paired statistics were recomputed from all 126 original process logs. Planned publication: https://antoniosanguigni.it/en (not yet published).
