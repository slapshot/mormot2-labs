# Framework capability and correctness review

Status: CODE_VERIFIED observations at bf51968f4862d197727495dcf264783830fbb0d8; hypotheses NOT_RUN. Before implementing, inspect upstream, official examples, contributor extensions, forum, MCP Daily and RTL. Review license, maintenance, error semantics and actual pin. No new framework or automatic product pin changes.

Filesystem: StringFromFile returns empty on missing/error/empty (core.os L8522–8543), opens sequential read before size check (posix L2268–2275); FileExists accepts FIFO as non-directory (posix L1959–1966). These are API semantics, not established bugs. Do not use ordinary blocking open on untrusted special files. FileFromString is not exclusive or private by contract. Probe filesystem in 54B.

TExternalProcess is upstream in core.os L6670–6840, also present at Agent pin 18b2c462. Contributor predecessor: https://github.com/flydev-fr/mormot2-extensions/tree/main/mormot-os ; discussion https://www.synopse.info/forum/viewtopic.php?id=7304. Do not add an extension dependency if official class suffices. Official tests: https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/test/test.core.base.pas#L4331-L4675.

54C review targets:
- Callback exception: thread Execute finally sets fOutputEof and fThreadDone; WaitFor returns child exit code, not an explicit callback failure (core.os L14014–14030, L14347–14365). Hypothesis: lost/truncated output with exit 0; reproduce with synthetic child and independent expected bytes.
- Destroy waits for fThreadDone without deadline (L14068–14081). A blocking callback may prevent cleanup; document caller contract and isolate negative probe with external watchdog. No self-Free in callback.
- DoOutput appends retained output/error with no explicit size budget (L14159–14183). For large output use bounded capture or streaming; resource policy, not necessarily defect.
- WaitFor can return -1 while output remains pending; termination is separate. Start state is one-shot. Qualify explicit argument vector, separate stderr, exit, timeout, drain and child cleanup.
- Historical fixes in Daily 2026-12-05 (3733320, 2c679f2) require pin inclusion check; no assumption of current defect.

Testing runner: concurrent counters, ignored automatic pool wait result and method attribution remain hypotheses pending isolated probes after functional migration. Classify API limitation, usage error, static suspect, reproduced defect, historical fix separately. No upstream submission without owner approval.

## EP-01 observation (2026-12-17)

[54C2 evidence](../evidence/lab54/54c2-process-callbacks/qualification.md): operator-reported ZERO_WITH_TRUNCATED_OUTPUT, wait=0, exit=0, captured=5/11, marker=1, injected=1, wait_error empty; 13 assertions and HeapTrc PASS. REPRODUCED_ONCE; actual compiled SHA, repeatability and callback contract pending. No confirmed upstream bug or patch.

EP01-A2: [controlled A/B evidence](../evidence/lab54/54c2-process-callbacks/qualification.md#ep01-a2--controlled-upstreamfork-comparison-2026-12-17). TEST_VERIFIED for the observed scenario at official bf51968f and fork cd41c08c, same clean Labs e7bfa775; 13/13 assertions and HeapTrc zero each. Official returns zero with partial callback delivery, candidate raises EExternalProcessCallback and preserves child exit zero. Contract and general regression remain open; historical statements above describe the earlier stage. No product pin change.

EP01-A3 candidate: [54C3 cross-stream isolation](../../labs/54c3-process-stream-isolation/README.md), 4 methods / 40 expected assertions. Same source, explicit official/candidate profiles, independent child marker, no assertions in callbacks. Exact exception class and opposite-stream delivery must be checked. NOT_RUN; frozen patch cd41c08c. Volume and lifecycle remain A4.

EP01-A3: [operator A/B evidence](../evidence/lab54/54c3-process-stream-isolation/qualification.md), 40/40 each, HeapTrc gates PASS, opposite stream preserved only by the candidate, both directions. Collector hashes pending. EP01-A4 [54C4 pipe drain](../../labs/54c4-process-pipe-drain/README.md) candidate: 2 MiB per stream, exact binary comparison, bounded timeout and cleanup. NOT_RUN; no patch change.

EP01-A3/A4 qualification: collector provenance now confirmed for both variants of both labs. [A3](../evidence/lab54/54c3-process-stream-isolation/qualification.md) 40/40 each; [A4](../evidence/lab54/54c4-process-pipe-drain/qualification.md) 42/42 each, zero HeapTrc blocks, both working trees clean. A4 demonstrates bounded drain and natural completion after a single callback fault on Linux. Official needed explicit cleanup after a real timeout; candidate reported the callback failure while preserving child exit zero and full 2 MiB opposite-stream delivery. No performance claim. A4 lifecycle coverage is limited to the owned primary process; descendants, blocked callbacks and other failure modes remain open. Next A5: run existing 54C regression and the pinned official TTestCoreBase._TExecutableCommandLine regression (DoRunRedirect and DoTExternalProcess), same toolchain for both revisions. No patch/product changes.

EP01-A5-R1: [existing API regression evidence](../evidence/lab54/ep01-a5-regression/qualification.md). Operator-reported 34/34 Labs and 575/575 official filtered regression per variant, HeapTrc gates PASS. Both revisions compiled successfully after correcting missing unit search paths in our command. No observed regression in exercised contracts; A6 and platform qualification remain open. No patch change.

EP01-A6A candidate: [54C5 repeated wait and lifecycle](../../labs/54c5-process-wait-lifecycle/README.md), 4 methods / 60 expected assertions, deterministic release gate, repeated completed WaitFor(0), nonzero child exit preservation, both callback fault orders, POSIX primary-child reaping check. Dual faults are serial; stdout reporting priority is characterized, not endorsed. NOT_RUN; patch frozen. A6B repeatability and healthy-path benchmark separate.

EP01-A6A: [qualification evidence](../evidence/lab54/54c5-process-wait-lifecycle/qualification.md), 60/60 each, clean pins and binary hashes, zero HeapTrc blocks, primary child reaping oracle passed. Dual failure stdout reporting priority confirmed in both fault orders. EP01-A6B: [repeatability script](../../scripts/lab54-ep01-repeat.sh), NOT_RUN; 10 repetitions of 54C2/54C3/54C5 and 3 of 54C4 per variant, 66 suite runs, 2512 expected assertion executions, 66 HeapTrc gates. One build per lab and variant, binary hash checked before/after each run, strict profiles, raw and clean logs under private evidence. Sequential repeatability only; no concurrency or performance claim. A6C healthy-path benchmark remains separate.
