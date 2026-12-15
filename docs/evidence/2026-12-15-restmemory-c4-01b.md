# RESTMEMORY-C4-01B — Native edge and lifecycle comparison

**Result: PASS (bounded native gate), 15 December 2026.** This does not close the whole C4-01 structural-refactoring phase; the official headless regression and remaining lifecycle review are still required before C4-02.

## Evidence integrity

- Uploaded run archive: [RESTMEMORY-C4-01B-20261215-160211-KsZkuBia.tar.xz](attachments/RESTMEMORY-C4-01B-20261215-160211-KsZkuBia.tar.xz)
- SHA-256: `07e43003ae30045650f01e6c7dddd8cd29f21337ae42ce61a51a2ff6a74fc541`; independently recomputed and matched the supplied checksum file.
- Archived runner SHA-256: `bb7b8b72d078d0b9e958d90141b43fcbe1b3949d9b6a939437fd41dc14fbbdb7`; byte-for-byte identical to the published C4-01B runner.
- Gate exit code: 0.
- Archive contains runner, gate log, provenance, results.tsv, four build logs, 52 test logs and 26 HeapTrc logs.

## Exact revisions

| Component | Revision |
|---|---|
| Framework C3 | `e2b75fd6530e1cbe865f0d740ac51875595d7bd0` |
| Framework C4-01 | `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07` |
| Labs/test source | `594d6a380ba9034102ed0a6c87d2528f112b4c0b` |
| C3 storage unit SHA-256 | `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e` |
| C4 storage unit SHA-256 | `54d597d724997b931d936f3e9a94451f44fd74fbdda0160344a899ac27a3df94` |

The runner used isolated detached worktrees and verified the expected C3/C4 commits and clean framework/Labs worktrees. C3 remained unchanged.

## Toolchain and host

Omarchy Linux, AMD Ryzen 9 6900HX (16 logical CPUs), FPC 3.2.5. All pinned hashes matched:
- FPC launcher `1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b`
- ppcx64 `cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13`
- Dynamic SQLite 3.54.1 library `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`
- `sha512-x64sse4.o` `4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592`
- `crc32c64.o` `62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3`
- `libdeflatepas.a` `195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5`

Each of the four builds (C3/C4 × debug/benchmark profile) completed without compiler errors and reported 73 warnings and 110 notes. Counts are identical; this does not assert every diagnostic text is identical. The benchmark profile was used for optimized functional testing only: **C4-01B contains no performance benchmark or timing comparison.**

## Native gate

52 executions: 13 probes per variant/profile, each run once in debug and once in optimized benchmark profile. Each group passed 427/427 assertions.

| Probe | Assertions per run | C3 | C4 |
|---|---:|---:|---:|
| Ordinary tracking | 11 | PASS | PASS |
| Mask diagnostic | 84 | PASS | PASS |
| Direct mask | 12 | PASS | PASS |
| Engine mask | 17 | PASS | PASS |
| Blocked batch | 21 | PASS | PASS |
| Explicit resolution | 33 | PASS | PASS |
| Concurrent flush | 58 | PASS | PASS |
| Capture rejection/exception | 34 | PASS | PASS |
| Lost acknowledgement | 6 | PASS | PASS |
| Empty deletion | 17 | PASS | PASS |
| Delete logger | 6 | PASS | PASS |
| Historical C3-R1 edge probe | 21 | PASS | PASS |
| New C4 edge/lifecycle probes | 107 | PASS | PASS |
| **Per profile/variant** | **427** | **PASS** | **PASS** |

Total: **1,708/1,708 assertions**, zero failed cases, all 52 process exit codes zero. All **26/26 debug HeapTrc logs** report zero unfreed memory blocks.

The recovered historical C3-R1 runner supplied the original 21-assertion `CleanTailAppendDelete` probe. The archive itself was not recovered, so byte identity with the original archived runner is not claimed. The probe source is preserved in Lab 53E and now runs against both C3 and C4.

The new 107 assertions cover:
- Dirty at first, middle and last positions; consecutive, sparse and dense dirty sets (65-row fixture).
- Mixed two Deletes, two Adds and two Updates, one batch, checking the result ordering and exact SQL destination state.
- Synchronous reentrant attempts from capture and send callbacks: no nested flush, no visible/resolvable in-flight snapshot, and configuration rejected while flushing; reconfiguration succeeds after completion.
- Injected send exception before SQL application: zero SQL effect, unresolved snapshot retained, reconfiguration and blind retry rejected, explicit `Resolve(generation, false)` permits the verified replay, exact SQL state checked.

The send-exception test models verified non-application, not an ambiguous remote acknowledgement. The existing lost-acknowledgement and resolution probes remain part of the same comparison.

## Decision and remaining work

C4-01B **PASS**. The C4 structural candidate passes the same bounded native suite as C3, including the recovered historical edge probe and the new lifecycle cases. No source change to the framework was made during this gate.

This is not yet a full C4-01 closure:
1. Run the available official mORMot2 headless regression suite on exact official/C3/C4 revisions with pinned environment and compare results.
2. Complete a focused source review of snapshot finalization, lock boundaries, object ownership and supported lifetime rules; explicitly retain unsupported concurrent-destruction scenarios as out of scope.
3. Keep performance work separate. No C4-02 optimization begins until C4-01C closes the official regression and lifecycle review.

No upstream Synopse push, product integration, dev/main merge or framework branch merge.
