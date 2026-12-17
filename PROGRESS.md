# Active campaign — RESTMEMORY-UPSTREAM-01C

## 17 December — UPDI-02 research closeout

[Verified results](docs/evidence/2026-12-17-restmemory-updi-02-results.md): 253 native assertions, ten clean heaps, 211852761 official assertions, 20 benchmark processes; indexed mutation +50.060%, fixed total -63.701% vs corrected upstream. Mutation target not met. Diagnostic only; freeze research, no further runs or merge.

## 17 December — UPDI-01-R1 direct upstream diagnostic complete

[Verified evidence](docs/evidence/2026-12-17-restmemory-updi-01-r1-results.md): exit 0, 253 native assertions, ten clean heaps, 21 official groups / 211,840,112 assertions (default disabled), 20 fixed-mixed processes. Indexed fixed flush −72.582%, fixed total −59.576%, mixed total −41.491% versus corrected upstream fdf0c; disabled fixed flush +5.848%. Diagnostic only, candidate frozen, no merge. Local evidence remains in build/evidence for manual private archiving. Runner 3b9fcad restores ANSI terminal output without altering raw logs.

## 17 December — UPDI-01 design branch, no implementation yet

[Contract](docs/evidence/2026-12-17-restmemory-updi-01-contract.md): independent Stable-ID Dirty Index experiment from official fix `fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8`, preserving best-effort persistence and default behavior. C5-05 frozen. Initial gate: at most 20 fixed-mixed processes at 100k, runtime hard cap 900 seconds, no 1M or realistic matrix without separate review. [Forum follow-up draft](docs/evidence/2026-12-17-restmemory-forum-followup-draft.md) not posted. DESIGN / NOT IMPLEMENTED / NOT RUN.

## 17 December — C5-05 1M diagnostic consolidated

[Verified evidence and upstream baseline clarification](docs/evidence/2026-12-17-restmemory-c5-05-diagnostic-1m-results.md): 30 processes, 9,458 passing assertions, six clean heaps, 35 independently reproduced comparison rows. Disabled fixed flush +3.751% versus C4-02B, -11.937% versus R1 (5/5 faster); indexed -98.039% versus C4-02B. C4-02B is not upstream. Retain C5-05 as diagnostic candidate, no further source changes or full campaign. Direct common-workload upstream comparison and assembly inspection remain open.

## 16 December — C5-04 complete, performance NOT_QUALIFIED

[Full decision and evidence](docs/evidence/2026-12-16-restmemory-c5-04-results.md): complete 1,230-process campaign, correctness PASS again, 241/408 performance criteria PASS, 167 NOT_QUALIFIED (exit 3). Indexed fixed flush at 1M −98.10%, mixed total −55.57%; disabled fixed flush +15.90%. Preserve evidence and candidate pins; no full repeat merely to seek PASS, no merge/upstream-ready proposal/Heartbeat integration. Review archived data and source before deciding whether a new candidate is justified.

## 16 December — C5-03-R1 correctness gate PASS; C5-04 ready

[Verified evidence](docs/evidence/2026-12-16-restmemory-c5-03-r1-qualified.md): archive jfu99Vk9, checksum verified, 60 native probes / 20,122 assertions / 30 clean HeapTrc, both fault suites complete, official and hardened 21/21 groups each, 423,363,009 official-suite assertions and zero failures. R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`; previous AV absent and exact ten exception allocations eliminated. C5-04 NOT RUN. Next: frozen runner `40df8bd8aad0ca6a836f019ecb5d21b930c89f5e` with `--with-c5-04`, protocol `4e72bf9364dfab9a835e7c187058db0e2711b6bd` unchanged. No merge or upstream proposal.

## 16 December — C5-03 initial gate FAIL; R1 fault-only candidate

[Evidence and R1](docs/evidence/2026-12-16-restmemory-c5-03-r1.md): 44 native logs, 15,017 passing assertions, 43 completed probe records, 13 clean heaps; debug disabled hardening ended with EAccessViolation and 10 unfreed blocks / 320 bytes after all 4,566 assertions passed. FPC RTL special EOutOfMemory lifecycle explains the ten leaked exception objects; teardown AV still requires runtime confirmation. Framework R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f` changes only test fault injection. Protocol amended before any timing; runner `40df8bd8aad0ca6a836f019ecb5d21b930c89f5e`. Next: rerun `--correctness-only`; no C5-04 until PASS. R1 NOT RUN; no merge.

## 16 December — C5-02 bounded crossover exploratory PASS

[Verified results](docs/evidence/2026-12-16-restmemory-c5-02-results.md): 2,462 assertions, 70 native probes, 17 clean HeapTrc reports, 84 timing processes, 2,232 matched contrasts, replay of five TSVs identical. All 38 scalar checks of the predeclared exploratory screen passed. At 1M random 10% flush -1.05% vs C4-02B and -21.02% vs C5-01; fixed-K flush -98.01%, mixed total -54.74%. Nine exact snapshot comparisons passed. Conservative cap sacrifices intermediate-density gains. Next: C5-03 correctness hardening, fault injection, compatibility audit and final pre-registered qualification; no further threshold sweeps required. Not upstream/production qualified; no merge or tag.

## 16 December — C5-02 bounded crossover candidate

[Candidate and predeclared screen](docs/evidence/2026-12-16-restmemory-c5-02-candidate.md). Framework `abcc2ff89d44ec73b667c38a8cb06ad65ee0e552`, Lab `7a3439a74d8641a33bc0e151b490bdb64d6bc912`, runner `f58c0ffab25d46be5ad638e3a663885921bef6f3`. Only cutoff policy changed (5% / 16,384 registration cap); exact wire differential and boundary tests added; same-block baseline/legacy/bounded comparisons at 100k and optional 1M. Bash/Python and full synthetic replay PASS. Real FPC compilation and measurements NOT RUN. C5-01 preserved, no merge.

## 16 December — C5-01 1M exploratory PASS

[Million-row results](docs/evidence/2026-12-16-restmemory-c5-01-1m-results.md): 1,822 assertions, 16 clean heaps, 42 benchmark processes; five TSVs independently replayed identically. Fixed-K flush -98.19%, mixed total -57.90%, sparse clustered 0.1% flush -96.55%. Random 10% flush +28.87%, same binary disabled/indexed +29.64%: material crossover regression. Preserve C5-01 as exploratory reference; next candidate should address crossover and remaining correctness audit. No final qualification, tag or merge.

## 16 December — C5-01 first candidate exploratory PASS

[Verified results](docs/evidence/2026-12-16-restmemory-c5-01-results.md): 1,822 assertions, 16 clean heaps, 84 benchmark processes, independent five-TSV replay PASS. At 100k and 0.1% dirty, indexed flush paired medians -88.22% random, -93.76% clustered, -89.09% alternating vs C4-02B. Fixed combined -68.67%, mixed total -47.37%; fixed mutation +61.32% remains a cost. Next: same candidate/runner at 1M, then complete differential correctness audit and pre-registered qualification. Opt-in only, no final qualification or merge.

## 16 December — C5-01 stable-ID dirty index implemented

[Candidate and gate](docs/evidence/2026-12-16-restmemory-c5-01-candidate.md). Fork `f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7`; Lab `4012476f50f53d9c4a67425a41066dbfcba9f93c`; runner `a6f4bbd4514790932e497c0e12e82fc254068c78`. Explicit opt-in; sparse sorted stable-ID capture, dense fallback, C1 snapshot/replay retained. Three builds, four existing native suites, new lifecycle tests and direct baseline/disabled/indexed timing at 10k/100k. Bash/Python and synthetic replay PASS; Pascal compilation and real campaign NOT RUN. No baseline changes or merges.

## 16 December — C4-04B 1M PASS; transition to C5

[Million-row evidence and decision](docs/evidence/2026-12-16-restmemory-c4-04b-1m-results.md): 21 processes, 1,281 assertions, 14 clean heaps; 216 observations, 432 paired contrasts; checksum and four-file independent replay PASS. Stop baseline-only campaigns. Fold C4-04C/C4-05 objectives into direct C5 candidate qualification. A2 remains NOT_QUALIFIED; no claim of dirty-index improvement yet.

## 16 December — C4-04B 10k/100k matrix PASS

[Verified results](docs/evidence/2026-12-16-restmemory-c4-04b-results.md): 39 native probes, 1,281 assertions, 14 clean heaps, 78 processes, 864 measured observations and 1,728 paired contrasts. Archive checksum and independent replay verified. Prefix reuse benefits sparse clustered workloads; random/alternating sparse flush remains slower than Official. Next: existing runner with `RESTMEMORY_LARGE=1` (six measured blocks, exploratory). Baselines unchanged.

## 16 December — C4-04B realistic workload candidate

[Protocol](docs/evidence/2026-12-16-restmemory-c4-04b-plan.md). Lab `0f1af10a1ea81e422b0b31226bca12774e68b5ef`, analyzer `d4938bb8a637e7f5d4e50f1d0d1f1c014ac45b9e`, runner `cb3bf2371f9159d3faae38ad18ddc4e509333945`. Three uninstrumented frozen variants, 12 scenarios, 10k/100k default matrix and separate opt-in 1M. Exact source/blob, Bash/Python and synthetic replay checks PASS; Pascal compilation and real campaign NOT RUN. No framework change or merge.

## 16 December — C4-04A.2-R1 diagnostic PASS

[Results](docs/evidence/2026-12-16-restmemory-c4-04a2-r1-results.md): 65 native probes, 2,135 assertions, 13 clean heaps, 52 processes; independent replay matched four TSVs. Clean/Disabled executable and storage hashes identical, archived disassembly identical, yet timings differ. Coarse/full macro phases agree directionally; profiling A2 remains NOT_QUALIFIED. Optional perf skipped. Next C4-04B uninstrumented realistic workloads; runner not implemented. Baselines preserved.

## 16 December — C4-04A.2-R1 diagnostic candidate

[Four-way protocol](docs/evidence/2026-12-16-restmemory-c4-04a2-r1-plan.md). Coarse framework branch `research/restmemory-c4-04a-coarse` at `e5b13570b25006798d046d8600084c134bf438b4`; R1 runner `8dbdaa89fcf2724b70675b3e6765e0d837850bb4`. 12 measured 100k four-way blocks plus warm-up, five builds, 65 native probes. Disassembly and optional perf evidence; terminal colors retained. Bash/Python and synthetic replay checked; real compilation/measurement pending. No baseline changes, A2 remains NOT_QUALIFIED.

## 16 December — C4-04A.2 data PASS / profiling NOT_QUALIFIED

[Results and next diagnostic](docs/evidence/2026-12-16-restmemory-c4-04a2-results.md). Archive SHA-256 verified, 39 native probes / 1,281 assertions / 13 clean HeapTrc reports; 156 benchmark processes, 576 measured phase samples and paired deltas. Replay reproduced all five result files byte-for-byte. 4 workload/cardinality groups within ±5% budget, 3 inconclusive, 17 outside. Baseline preserved. A2-R1 proposed to isolate code generation, instrumentation and environmental confounding before requalification; not implemented. No algorithm changes.

## 16 December — C4-04A.1-R1 PASS / C4-04A.2 candidate

R1 archive independently verified: 1,281 assertions, 39 native probes, 13 clean HeapTrc reports, 18 benchmark processes. [Evidence and A2 protocol](docs/evidence/2026-12-16-restmemory-c4-04a2-plan.md). A2 runner `8c15b50866032476cb954e876f441540ca23f149` and analyzer `24242e5abd2de606c5bcddc6d44cefaffab43eef` published and locally syntax/replay checked; actual campaign NOT RUN. Terminal-only ANSI colors, raw evidence unchanged. 24 matched pairs per cardinality, strict per-workload ±5% diagnostic budget; successful collection is not equivalent to qualification.

## 16 December — C4-04A.0 PASS; C4-04A.1 candidate published

- [A0 reporting replay](docs/evidence/2026-12-16-restmemory-c4-04a-a0.md): operator output reviewed, three parser tests, 450 RSS values match raw logs, all timing TSV rows unchanged, exit 0. No rerun of historical benchmarks.
- Framework diagnostic branch `research/restmemory-c4-04a-profile` at `2fac4004ed51b94976f04affe6bb9d7043d0605a`, two commits above C4-02B, only storage unit changed. Stripping RESTMEMORY_PROFILE conditional blocks restores baseline source ignoring whitespace. No optimization. Local per-call profile with thread-local completed sample; phase boundaries, visits on completed passes, expected array resize requests/time (nested), payload bytes, clock calibration. Failed/partial captures may have incomplete counters. Phase hold estimates include unlock boundary overhead; final managed cleanup not fully included. Idle report is last of 100 calls.
- Lab source `647ded151ef4b427d32a6b883f06b847b87bf088`. [Smoke runner](scripts/qualify-restmemory-c4-04a1-smoke.sh) at `d26c242fdcf206bd291747c93b97f96d94ad2f98`; Bash and embedded Python syntax verified, Git blob matched; NOT compiled/executed. Three builds, 39 native probes, 13 debug heaps, 18 benchmark processes (two measured pairs per size). Exploratory only; allocation instrumentation, contention, full balanced qualification and C5 remain open.

## 15 December — C4-04A profiling protocol drafted

- New isolated branch from qualified Labs tag f4ed4ffc; both frozen tags verified against declared commits. [Profiling protocol](docs/evidence/2026-12-15-restmemory-c4-04a-plan.md). Source inspection confirms positional scan complexity, compacting array deletion, unlocked public tracking helpers and exclusive StorageLock(false).
- Next bounded gate A0: corrected summarizer replay on immutable original 450 logs; then A1/A2 probe design/qualification. No instrumentation implemented or executed; no algorithm changes or merge.

## 15 December — C4-03 unified six-way campaign executed; PASS with RSS report correction

- [Qualified aggregate results](docs/evidence/2026-12-15-restmemory-c4-03-unified-results.md): archive RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3.tar.xz, SHA-256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7, gate exit 0.
- Six configured official headless suites, 126 group executions, 1,270,069,812 assertions, zero failures. 130 native probe executions, 4,270/4,270 assertions, 65 clean debug HeapTrc reports; 450 benchmark processes and 24 matched blocks per cardinality independently checked.
- At 100k, C4-02B vs official: middle -27.536%, last -41.142%, sparse tail -29.854%, idle -38.882%; insert +6.864%, dense +3.299%, sparse head +27.603%, first +31.871%, corrected peak RSS +12.828%. Vs C4-01 the three positional/sparse-tail gains reproduced in 24/24 pairs.
- Report defect: one-group regex result truncated VmHWM to one digit. Corrected summarizer and added regression test; independently recalculated all 450 raw samples; original timing summaries verified. Original archive remains unchanged, raw evidence private. Patched script not yet rerun on workstation.
- Next: review contribution and remaining end-to-end/mutation/lock/deletion workloads; no framework edits, merge, upstream submission or product integration.

## 15 December — C4-02A characterization and C4-02B qualification completed

- C4-02A archive: `RESTMEMORY-C4-02A-20261215-174359-Eb0aXK04.tar.xz`; SHA-256 `05b756b8cad76a3c8a851664e8ccc33bab80911c73476f9ba5f21fe19365be66`; archive gate exit 0. 150 benchmark processes (C3/C4 × 3 sizes × 25 repetitions), 24 matched pairs per size plus one warmup. All logs contain the pinned SQLite source ID and both benchmark records; no sample is missing.
- C4-01 is a structural extraction, not an optimization. At 100k rows, paired median C4/C3 changes: insert +0.493%; sparse head -0.041%; dense +1.173%; single first +3.512%; middle -5.072%; last -1.569%; sparse tail -2.256%; 100 idle flushes -0.583%; VmHWM -0.117%. Dense 100k has an IQR of +0.760% to +2.039% and C4 is slower in 20/24 pairs: record as a small possible extraction overhead, not a general regression claim.
- C4-02A phase order was fixed (first→middle→last; sparse head→tail). Absolute position differences are therefore confounded by warm-cache/order effects and are not accepted as proof of position cost. See [C4-02A results](docs/evidence/2026-12-15-restmemory-c4-02a-results.md).
- Source inspection found that, with no pending deletions, `firstDirty` is discovered under `StorageLock`; the Add pass already starts there, but the partial-Update and flag-clear passes restart at index zero. The prefix before `firstDirty` is still clean while the lock remains held.
- C4-02B framework candidate: branch `research/restmemory-c4-02b`, commit `4057ba7ec219c60e0e183d0115647e35c4698cb1`. Exactly two additional `inc(p, firstDirty)` operations start the Update and clear loops at the proven-clean prefix boundary. When deletions exist, `firstDirty=0`, preserving the full scan. No fields, allocations, mutation-path changes, lock-boundary changes, batch ordering changes, or API changes.
- Balanced benchmark branch: `feature/lab-restmemory-c4-02b`; benchmark source commit `05858a54e9f58eb3ce92b327a66bb7d2e0046190`; qualification runner added in commit `9372e557717b30d47290924a600aa537e2ed7dc5`. Six permutations balance first/middle/last phase order; sparse head/tail order alternates. Qualification completed: archive `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz` (SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`, exit 0), 1,708/1,708 native assertions, 52/52 probe executions, 26 clean HeapTrc reports, 150 benchmark processes and 24 matched pairs per cardinality. At 100k, paired median changes: middle -38.571%, last -53.392%, sparse tail -40.279%; each improved in 24/24 pairs. See [C4-02B qualified results](docs/evidence/2026-12-15-restmemory-c4-02b-results.md).
- Candidate is qualified for this tracking/flush scope but remains isolated. No merge into the framework baseline, upstream push or product integration. Broader durability, crash recovery and lifecycle gates remain open.

## Remote handoff — verified 15 December 2026

- Labs branch `feature/lab-restmemory-c4-02b` is published on GitHub. The results and sanitized audit bundle were committed in `d5bbc600153ff8466a27195f169b10708f4ec09b`; subsequent handoff/provenance updates are included in the current branch head; it contains the C4-02B source, qualification runner, English/Italian result and progress documents, and the sanitized audit bundle `docs/evidence/RESTMEMORY-C4-02B-audit.tar.xz` with its SHA-256 file.
- Executed runner snapshot SHA-256: `efbc2fe9455161e261a874f8aa72f1636f36bb780e820b6298b0587a15732c43`. It is not byte-identical to the checked-in runner blob (`b00c4787d4016da770de33e433d9eaed9c67edbf`); the exact executed copy is preserved in the audit bundle. Use that snapshot for strict reproduction of this run; review the checked-in runner before using it for a new run.
- Full raw evidence archive `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz` is attached to the originating ChatGPT conversation and was verified against SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`. The sanitized audit bundle is the portable Git-tracked copy; it omits local hostname and absolute home paths.
- Labs default branch `main` is `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`; `dev` is `ddef66a3fd82689953d3a9d405397b83c95f2f59`. The feature branch is intentionally isolated and contains the RESTMEMORY campaign. `dev` has one additional commit not in `main`, touching only four Lab 44 README files; it was not merged into this experiment branch. Do not merge blindly.
- Framework fork `slapshot/mORMot2` uses `master` as its default branch. The candidate branch `research/restmemory-c4-02b` is online at `4057ba7ec219c60e0e183d0115647e35c4698cb1`; its baseline branch `research/restmemory-c4` is `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`. The candidate is exactly one commit ahead and changes only `src/orm/mormot.orm.storage.pas`. It has not been merged into the fork's default branch or pushed to `synopse/mORMot2`.
- The qualification used isolated bare clones/worktrees and did not modify the ordinary source checkouts. Exit 0 triggered cleanup of the temporary qualification worktree. No pull request or merge was created.
- Home continuation: fetch and switch to `feature/lab-restmemory-c4-02b` in the Labs clone; for the framework candidate, fetch the `slapshot/mORMot2` fork and switch to `research/restmemory-c4-02b`. Verify the pinned SHAs above before any further changes.

## 15 December — C4-01C source/lifecycle review PASS

- Source review of flush admission, capture/snapshot ownership, unlocked send/result validation and finalization is PASS; see [C4-01C protocol](docs/evidence/2026-12-15-restmemory-c4-01c-plan.md). Discovery remains in capture under one lock by design; no extra wrapper added. Concurrent destruction remains out of scope.

## 15 December — C4-01C runner history: first attempts BLOCKED, corrected runner passed

- [Official headless comparison runner](scripts/qualify-restmemory-c4-01c.sh) (SHA-256 `b351ca69066f9478a7121880c270d245b5ed2a4b502e03f3d3e658e020c33377`) and [protocol](docs/evidence/2026-12-15-restmemory-c4-01c-plan.md). It rebuilds official/C3/C4 from exact pins, using FPC 3.2.5, x64mm/O3, dynamic SQLite 3.54.1 alt1 and OpenSSL 4.1.1; runs `mormot2tests --nontp --fullthreads` sequentially under short `/tmp` paths. Requires 21 groups, zero failures and reconciled group/overall totals. CRLF-aware `git diff --check` added after the first run exposed the unit's native CRLF endings; verified against a synthetic CRLF Git diff. Two initial attempts reached the official build but stopped before test execution because the ECC/JOP unit paths were missing. The corrected runner added and verifies both directories; the subsequent full comparison passed (see [C4-01C evidence](docs/evidence/2026-12-15-restmemory-c4-01c.md)). The runner now streams compiler and test output directly to the foreground terminal with `tee`, while retaining the same logs in its evidence archive; no background process or `tail -f` is needed. Raw logs stay local. The official headless C4-01C suite and source/lifecycle review are PASS; C4-01 is complete. C4-02 planning is next; concurrent destruction remains out of scope.

## 15 December — C4-01C official headless comparison PASS; C4-01 complete

- [C4-01C evidence](docs/evidence/2026-12-15-restmemory-c4-01c.md): official 211,886,358 assertions, C3 211,712,414, C4 211,634,604; 21/21 groups and zero failures in every revision; all exits 0. Runtime 54.49s / 53.15s / 54.75s. FPC 3.2.5, x64MM/O3, SQLite 3.54.1, OpenSSL 4.1.1; no unresolved runtime libraries. One identical non-fatal warning per build in `mormot.core.threads.pas(738,15)`.
- Both uploaded evidence archives passed SHA-256 verification. Full comparison archive: `2b670a288a1255c19897208830645f7f4b059a65af83e0fc383435006841bc06`; separate preflight archive: `5b8f0800796e53a7bfb4bcaca827d75bfce7533877103385e7f11cbf5ad9a5fb`.
- Final source/lifecycle review PASS: official→C4 diff remains limited to `src/orm/mormot.orm.storage.pas`; extraction preserves capture/send/finalization invariants. No algorithmic optimization, merge or upstream push. C4-01 is complete; C4-02 design/qualification is the next step.

## 15 December — C4-01B verified PASS

- [C4-01B evidence](docs/evidence/2026-12-15-restmemory-c4-01b.md): 1708/1708 assertions, 52/52 native executions, 26/26 debug HeapTrc logs with zero unfreed blocks; four C3/C4 debug/optimized builds, exit 0. Historical 21-assertion C3-R1 edge probe and 107 new edge/lifecycle assertions pass against both revisions. FPC/SQLite/static dependency pins match. No performance benchmark in this gate. C4-01C official headless regression and final lifecycle review remain open.

## 15 December — C4-01A verified PASS

- [C4-01A evidence](docs/evidence/2026-12-15-restmemory-c4-01a.md): 1196/1196 assertions, 44 native executions, 22 zero-block HeapTrc reports, 150 benchmarks, exit 0; independently recomputed statistics. FPC/SQLite pins matched and C3 release hash matches historical binary. At 100k C4/C3 paired medians insert -0.084%, sparse -0.287%, dense -0.005%, idle -0.696%, HWM 0%; all IQRs include zero. No systematic regression observed; no speedup or statistical equivalence established. C4-01B native edge/lifecycle gate PASS; C4-01C official headless regression remains before C4-02; concurrent destruction remains out of scope.

## 15 December — C3 recovered and C4-01 implemented

- [Recovery and C4-01 candidate](docs/evidence/2026-12-15-restmemory-c4-01-candidate.md): original sources recovered and published to the personal fork; remote C3 checksum matched. Framework branch research/restmemory-c4, candidate `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`. At initial candidate creation no build/runtime test had been run; this was subsequently superseded by C4-01A and C4-01B qualification. C3 remains frozen.

## Historical 15 December — initial recovery blocker (resolved)

- [C4-00 source-recovery evidence](docs/evidence/2026-12-15-restmemory-c4-00-source-recovery.md): the official mORMot2 commit `80bfb37efa3dadca3d91ba789af220b55e46dc87` was recovered from GitHub and its parent verified as `6289463a555345c5dd835e5d193e546c6c55d656`. At that revision, `src/orm/mormot.orm.storage.pas` has Git blob SHA-1 `e68fd81994b651cfa17a28d19fb7f5ee907b70f2` (this is not the requested C3 file SHA-256).
- The local C3 candidate `e2b75fd6530e1cbe865f0d740ac51875595d7bd0` was not found in `slapshot/mormot2-labs` or `synopse/mORMot2`; GitHub commit search returned no result. The previous workstation inventory (15 Dec, 08:43 UTC) also reported it missing from all examined framework worktrees and found no RESTMEMORY archive/evidence in its scanned locations. Public C3 evidence records the expected storage-unit SHA-256 `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e` and C3-R1 archive SHA-256 `dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938`, but does not contain the source bytes or candidate diff.
- **Gate result: PARTIAL / BLOCKED.** The official baseline is recovered; exact C3 is not. Its required SHA-256 cannot be verified. No C4 source changes, builds, tests or benchmarks were made. C4-01 and C4-02 remain NOT STARTED. Do not reconstruct C3 from paper excerpts or proceed with refactoring until the original source/commit object or an exact source archive is recovered and hash-verified.

## 14 December — FULL-R1C PASS

- [Verified full-suite evidence](docs/evidence/2026-12-14-restmemory-upstream-01c-full-r1c.md): same binaries, short runtime paths, four AF_UNIX preflight checks PASS. Official 0/211808360 failures, C3 0/211720444; 21 group totals independently verified per variant, gate exit 0. Prior socket blocker resolved. Headless available suite only, NTP disabled, Oracle skipped, DuckDB server no assertions. Extended Labs, Debian and lifecycle review remain open. Forum wording: experimental approaches; still exploring mORMot2 internals; no self-deprecating claim about developer competence. On 15 Dec the operator opened a separate C4 study before publication; C3 remains frozen and unchanged. C4 has no source changes or runtime gates yet.

## Historical 14 December — FULL-R1B and publication decision

FULL-R1B archive SHA-256 `666bad79aca282a02f7177a99187b5886a064653681cfb98a18468181a01f1ed`: both builds succeeded, official 5/211006554 failures, C3 5/211218009 failures, same Multi thread process cascade after Unix socket bind error. Path length is a hypothesis; rerun with short executable directories. SQLite Memory (1600877 assertions), Insert failure (15) and Storage track changes (50) pass on both. No full-suite PASS claim. Freeze C3. Publish problem-first FluxBB report with C1/C2/C3 code excerpts, same-session overhead and explicit limitations; PDF with full data and figures. At that point, extraction of private methods was deferred until AFTER forum publication. This historical decision was superseded on 15 Dec by the separately scoped C4 study; C3 remains frozen. No product integration.


## Current handoff (supersedes historical next steps below)

- **C4-01B PASS:** [evidence](docs/evidence/2026-12-15-restmemory-c4-01b.md) · [runner](scripts/qualify-restmemory-c4-01b.sh). 1708/1708 assertions, 52/52 executions, 26/26 zero-block HeapTrc reports; C3 and C4 pass the same 427-assertion profile. C4-01C runner published, NOT RUN: [protocol](docs/evidence/2026-12-15-restmemory-c4-01c-plan.md) · [runner](scripts/qualify-restmemory-c4-01c.sh). Run official/C3/C4 headless regression and final lifecycle/ownership review. No C4-02 before C4-01C PASS.
- [Technical note v0.1 (English pre-publication draft)](docs/evidence/2026-12-14-restmemory-upstream-01c-technical-note.md): official baseline, C1 contract, functional gates, paired performance results, archive hashes and limitations. Raw archives remain private.
- Upstream accepted fixes A/B/D in `80bfb37efa3dadca3d91ba789af220b55e46dc87`; C remains a separate investigation. C1 port local commit `0b6e475c8411e7528cd336cc32c22faa8b68553d`; executed Labs `512f0f37d4a5366a96896b997746f9db0e14fe46`. This documentation commit is not a tested source revision.
- R1 linking blocked by absent ignored static objects; R1B provisioned verified objects, 124 assertions (112 passed, 12 expected defect failures), 10 executions, 5 zero-block debug reports. R3A 270/270, 8/8 debug runs; R4A 510/510, 24/24 runs, 6 zero-block reports. R4B 126/126 workloads, 20 measured pairs per size; see technical note for actual results. All four completed gates exit 0.
- [C2-R1B verified evidence](docs/evidence/2026-12-14-restmemory-upstream-01c-c2-r1b.md): R1 preflight failure preserved; R1B 598/598 native assertions, 22/22 executions, 11 zero-block HeapTrc reports, 171/171 workloads, exit 0. C2 local commit `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`. At 100k C2 vs C1 paired median insert +0.080%, sparse −4.805%, dense −0.004%, idle −9.938%, HWM −1.800%. Evidence independently recomputed.
- [C3-R1 verified evidence](docs/evidence/2026-12-14-restmemory-upstream-01c-c3-r1.md): 640/640 assertions (598 C3 + 21 edge each C2/C3), 24/24 native runs, 13 zero-block reports, 300/300 workloads; local C3 `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`. At 100k C3/official idle −38.095%, C3/C2 idle −41.020%, HWM −0.780%. Freeze C3; official available headless comparative suite now PASS (FULL-R1C); extended Labs and independent review remain open. Paper charts pending.
- Synopse post published according to operator; addendum drafted, publication not independently verified; PDF publication not verified. C2/C3 are experimental optimization attempts; no performance or production claim before evidence. No merge to dev/main; Official Insert Failure and Storage Track Changes pass on both revisions; extended review remains open.

---

## Historical handoff (12 December; retained for provenance)

# Active campaign — RESTMEMORY-01G

Updated 2026-12-12 (Europe/Rome) · Branch `feature/lab-restmemory-01` · R7E PASS · upstream report preparation next.

**Resume here, not from a historical chat.** Read [AGENTS.md](AGENTS.md), this file and only the linked specifications/evidence needed for the task. This is the current-state index; dated evidence and [RESTMEMORY roadmap](docs/RESTMEMORY.md) are the historical ledger. [Italian version](PROGRESS.it.md). Never infer completion from a candidate heading. Record observed outcomes and update both progress files after each gate; preserve failed attempts.

## Established state

The campaign started to qualify TRestMemory for a possible Heartbeat monitoring persistence strategy. Labs 53A–E cover CRUD, storage lookup, scaling, snapshots and tracking; [full roadmap and contract](docs/RESTMEMORY.md), [Lab 53E](labs/53e-restmemory-tracking/README.md), [issue #3](https://github.com/slapshot/mormot2-labs/issues/3). The full RESTMEMORY roadmap (concurrent flush, SQLite baseline, group commit, bounded queue, journal/replay, daemon lifecycle, atomic snapshots, soak and Heartbeat integration) is not complete. This detour is specifically the tracking defect qualification.

| Patch | Defect or contract | Latest evidence |
|---|---|---|
| A | MainEngineAdd returns forced ID after failed INSERT; return zero on failure | [R4](docs/evidence/2026-12-11-restmemory-01g-r4.md), [R4B](docs/evidence/2026-12-11-restmemory-01g-r4b.md), 15 suites per variant, 998 assertions combined |
| B | Last deletion skipped when resident count reaches zero; safe empty traversal and defensive logging | [R5](docs/evidence/2026-12-12-restmemory-01g-r5.md), [R5B](docs/evidence/2026-12-12-restmemory-01g-r5b.md), [R5C](docs/evidence/2026-12-12-restmemory-01g-r5c.md) |
| C1 | Fail-closed retained immutable batch, exact row results, explicit generation-token resolution; never blind replay | [R6A](docs/evidence/2026-12-12-restmemory-01g-r6a.md), [R6B](docs/evidence/2026-12-12-restmemory-01g-r6b.md), [R6C](docs/evidence/2026-12-12-restmemory-01g-r6c.md), [R7A](docs/evidence/2026-12-12-restmemory-01g-r7a.md), [R7B](docs/evidence/2026-12-12-restmemory-01g-r7b.md), [R7C](docs/evidence/2026-12-12-restmemory-01g-r7c.md) |
| D | Non-unique EngineUpdate reads uninitialized modified; pass @modified to FillFrom | [R7D4](docs/evidence/2026-12-12-restmemory-01g-r7d4.md), [R7D5](docs/evidence/2026-12-12-restmemory-01g-r7d5.md), isolated D debug/release 226/226 |

C1 is a candidate API, not an accepted upstream contract. R7A 143/143 candidate checks; R7B 123/123; R7C 157/157. R7D4 744/744 corrected candidate assertions; R7D5 formal exit 0, 496/496 candidate assertions, 17/17 candidate executions, 17/17 debug heap reports zero unfreed blocks. Original failures and intercepted exceptions retained, not counted as passes. R7D6 36/36 workloads and SQL oracles completed. At 100k rows median ABD → ABC1D: insert 50.434→52.656 ms; sparse 2.557→2.922 ms; dense 77.593→80.793 ms; idle100 44.356→49.261 ms; HWM 36192→41356 KiB. See [R7D6 protocol and limits](docs/evidence/2026-12-12-restmemory-01g-r7d6.md). No disk durability, performance SLA or production readiness claim.

## Exact reproducibility profile

- Official experimental baseline: `d3eb95d0cfcc80f25f6093781800564858f46117`; earlier historical reproduction pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff.
- Qualified local A ad3397bdd48e189eb127f9c6aff8e6cb40887eb8; B e69013e03f20ef53db15f508befbf07a8710b33e; AB 37b28c0a2f88a062ae572f0d40a5e4ce1740cf91; ABC1 09a975734603a54ec7379bd2933c5eb38db562f0.
- Latest exact combined pair ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`; isolated D rerun `51b04758ad0a174cd8ddcfe9c2e069d54a25eb6f`. These are local commits, not upstream release pins.
- Latest executed Labs source revision `01584317ba1a21e6f808b25120599ac186b039fb`; orchestration hashes in R7E evidence, published code matches the archived scripts. Do not imply later consolidation commits were executed.
- FPC 3.2.5 (binary SHA256 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b); dynamic SQLite 3.54.1 alt1, library SHA256 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a. Exact source ID: 2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1. Do not confuse with another official SQLite build.
- R7D5 and R7D6 archive SHA256 and protocols in linked evidence; raw logs stay local. Framework worktrees are retained. Pass the operator's actual R7D4 directory containing mormot2-abd and mormot2-abc1d, validate exact revisions and clean sources. No absolute private paths in public docs.

## R7E — verified PASS; upstream reports next

- [R7E runner](scripts/qualify-restmemory-r7e.py) and [protocol and final evidence](docs/evidence/2026-12-12-restmemory-01g-r7e.md): 30/30 builds, 40/40 executions, 1370/1370 assertions, all 40 HeapTrc reports zero unfreed blocks, exit 0. Earlier failed orchestration attempts retained.
- [D forum draft](docs/evidence/2026-12-12-restmemory-patch-d-forum-draft.md) uses the isolated R7D5 evidence. The source check still found the missing output mask on reviewed Synopse master. Keep A, B and D independently reviewable. The publication and maintainer status of the earlier A/B drafts remains unverified. Publication requires explicit authorization.
- C1 remains a separate API discussion. [Open issues and resolution rules](docs/evidence/2026-12-12-restmemory-01g-r7e.md). Resume the wider RESTMEMORY roadmap after tracking qualification decisions. Heartbeat remains on its official pin.

## Working method

Use repository specifications and evidence as the authoritative handoff, not repeated long chat summaries. Native TSynTestCase/TSynTests, external Python only for independent oracles/orchestration/reporting; debug separate from release. Preserve previous failures, record decisions and blockers, keep raw logs and sensitive infrastructure out of Git. No force-push, merge to dev/main, upstream changes or product dependency change without explicit approval. Current next task is independent upstream report preparation; this document does not authorize unrelated work.


## 15 December — C4-01C first execution blocked at official build

- Three uploaded archives were checksum-verified: `18dbbeedd4559e5b720ba337ad0d23338e4861e2944c99e1a7b7dd1db03bc2ae` (16:45:59 full attempt), `ebe86dfdd2bc43a3ec9d4a2337bfbc837658662dc053e6734886f28162ddeac2` (16:46:39 dependency preflight only), and `70c4238f5cbb3f0843a62f3932a29af99f9e8b248429b9310219abda37f9908b` (16:46:39 full attempt). Both full attempts passed dependency preflight, source checkout and C3/C4 source hashes, then stopped compiling the official revision at `test/mormot2tests.dpr(62,3)`: `Can't find unit mormot.tools.ecc`. No test executable ran and no suite results were produced.
- Root cause in the runner: its FPC `-Fu` list omitted `src/tools/ecc` and `src/tools/jop`, although the pinned test DPR explicitly references both units (lines 62–63). The units are present in the official commit. The runner now adds both directories, verifies both files in every checkout, records their SHA-256 values, and checks that the files are identical across official/C3/C4. This is a runner/build-path correction only; no framework source or candidate commit changed. New runner SHA-256: `af7d075e7b6f0985e1f09cbb6f4f6f4361e665f1d222881fd2c0712d96b7d96c`. Re-run all three variants sequentially; do not infer a regression result from these blocked attempts.
