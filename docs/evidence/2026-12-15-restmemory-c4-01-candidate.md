# RESTMEMORY-UPSTREAM-01C-C4 — Recovery and first structural candidate

15 December 2026. **Source recovery PASS; C4-01 candidate implemented, NOT RUN.**

## Recovered, immutable reference revisions

The operator recovered all original framework commits on the workstation used for the C3 experiments. The earlier failed searches were on another workstation. The original C3 source checksum matched. A verified full-history local Git bundle preserves all four refs (SHA-256 `f3b36a5f09d84b77709e68ff7b1e90d6101f3c861ab4bc675577f370c6b723b3`). No raw evidence was published.

The operator pushed the exact original commits to the personal public fork using an atomic push; remote refs and commits were subsequently checked independently via GitHub. All four original refs remain frozen.

- [Official](https://github.com/slapshot/mORMot2/commit/80bfb37efa3dadca3d91ba789af220b55e46dc87) — `research/restmemory-official`
- [C1](https://github.com/slapshot/mORMot2/commit/0b6e475c8411e7528cd336cc32c22faa8b68553d) — `research/restmemory-c1`
- [C2](https://github.com/slapshot/mORMot2/commit/83dcba688640c8632d0f9fa082faab9ed1ce5f8e) — `research/restmemory-c2`
- [C3](https://github.com/slapshot/mORMot2/commit/e2b75fd6530e1cbe865f0d740ac51875595d7bd0) — `research/restmemory-c3`

C3 is a direct child of C2; the cumulative official-to-C3 comparison is three commits ahead, zero behind, with only the storage unit modified. Downloaded the exact remote C3 unit as Base64, decoded its original bytes and independently computed SHA-256 `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e` (208340 bytes, Git blob `0c2fe911ec00be86a58974a050f9bae614b66fa7`); matches original evidence. No reconstruction.

## C4-01 structural candidate

- Framework fork branch: [research/restmemory-c4](https://github.com/slapshot/mORMot2/tree/research/restmemory-c4)
- Candidate: [724ad6d540561ebf7f5136f9fc1cbd7041fd6a07](https://github.com/slapshot/mORMot2/commit/724ad6d540561ebf7f5136f9fc1cbd7041fd6a07)
- Direct parent: C3, exactly one commit ahead and zero behind.
- [Diff](https://github.com/slapshot/mORMot2/compare/e2b75fd6530e1cbe865f0d740ac51875595d7bd0...724ad6d540561ebf7f5136f9fc1cbd7041fd6a07): one unit, ASCII CRLF retained. Remote round-trip content equality verified.

Three nonvirtual private methods own distinct phases: CaptureTrackedChanges (capture lock, clean/rejected/ready distinction, snapshot publication), SendTrackedChanges (writable copy, generation increment, per-operation result checks), CompleteTrackedChanges (clear only on success and release running state under lock). TrackChangesAndFlush retains admission, exception/logging policy and batch ownership. The original 197-line method becomes 64 lines; total implementation grows modestly. No public API or class fields added. Managed buffers remain caller-owned via var parameters through completion; no resident pointer escapes capture. Original delete/add/update ordering, first-dirty discovery, growth rule, update and clear scans, lock acquisitions, replay behavior and batch-free-before-completion order are retained by construction. Static source review is not proof of semantic equivalence, especially under callback reentrancy, exceptions or compiler-dependent lifetime behavior.

No algorithmic optimization, instrumentation, new dependency or product change. No push to Synopse upstream or Labs dev/main.

## Qualification prerequisites and next step

Historical source/profile pins identified: Labs `512f0f37d4a5366a96896b997746f9db0e14fe46`; FPC 3.2.5 launcher SHA-256 `1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b`; ppcx64 SHA-256 `cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13`; SQLite dynamic library SHA-256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Recheck actual host binaries before compiling. Historical C3-R1 exact orchestration and extra edge export remain to be located in the original private evidence; the public Labs native source and build runner are accessible at the tested pin. Do not equate a new paired harness with the historical one.

C4-00 source recovery is complete; current toolchain and exact historical runner verification remain pending for full reproducibility. C4-01 is a source-only candidate, not qualified. First compare C3/C4 using the unchanged Lab 53E native probes (11 per profile, 299 assertions per profile per variant), debug HeapTrc and independent O2 release build, then pair flush-bench at 1k/10k/100k. Recover historical edge probe and qualify lifecycle/reentrancy and all additional C4 plan cases before closing C4-01. No C4-02 changes before runtime equivalence and benchmark review. No performance gain claimed.

The operator reports the earlier Synopse post is published; follow-up links were drafted, publication of the addendum is not independently verified.
