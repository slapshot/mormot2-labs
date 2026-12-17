# Lab 54 — Native testing and Python replacement

2026-12-17. Status: CANDIDATE / NOT_RUN. Supersedes the provisional Lab 53 testing roadmap; 53a–53e belong to RESTMemory. Lab 54 was checked against the visible Labs branches. Base: ddef66a3fd82689953d3a9d405397b83c95f2f59. No Codex; direct source review and GitHub edits, local operator build and execution.

## Objective

Replace Python tests with Object Pascal/mORMot2 when native tests preserve the original observable contract, independence of expected results and external coverage. Keep the existing Python tests until equivalence is demonstrated. Do not equate implementation language with oracle independence. Reuse the native runner. Study and qualify concurrency and performance after the native-first migration capabilities are understood.

| Lab | Acceptance |
|---|---|
| 54A native test fixtures | Three published methods, 11 expected assertions, isolated fixtures, explicit expected values, exact exception class, zero failures and HeapTrc zero. |
| 54B filesystem | POSIX temporary fixtures; file bytes, permissions, symlink, hardlink, FIFO, directory and bounded reads; no production files. |
| 54C CLI/process | Invoke an independent executable, capture separate stdout/stderr and status; deadline and child cleanup; explicit expected behavior. |
| 54D wire | Loopback scripted HTTP peer, raw fixture bytes, status, headers, replay and error semantics; no shared production oracle. |
| 54E persistence | Real SQLite, independent expected rows and rollback checks; retain independent external oracle as needed. |
| 54F negative runner | Expected failures, exceptions, zero execution, timeout, exit status, teardown. |
| 54G contracts and mutation | Traceability, independently specified outcomes, synthetic incorrect implementations. |
| 54H concurrent assertions | Independent counts, worker errors and joins; deferred. |
| 54I parallel test execution | Isolation and measured performance; deferred. |
| 54J playbook | Revision-specific recommendations and remaining Python responsibilities. |

## Application mapping (initial remote Agent dev inspection)

- tests/check_wire.py: ConfigurationTests (validation, credentials, permissions and filesystem), WireTests (CLI and HTTP responses), ProcessTests (signals and lifecycle).
- tests/check_enrollment.py: enrollment/pending state and ACK loss; defer until filesystem, CLI and HTTP capabilities are qualified.
- tests/check_product_enrollment.py: real product integration, browser fixture and SQLite oracle; retain pending independent equivalence.
- tests/agent-core.lpr already uses TSynTestsLogged and RunAsConsole. Existing native tests are not replaced.
- Local Agent may contain newer uncommitted changes. This is not a verified current local inventory.

## Source and gate

[mormot.core.test.pas at bf51968f](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.test.pas): lifecycle L793–831 and L1611–1714; Check/CheckNot L858–879; CheckRaised L1054–1081; runner result L1739–1766. The existing lab.native.runner checks Run, positive assertions and both failure counts. Use the existing build and native test scripts; check exact method/ assertion counts in addition to the generic gate. Preserve local raw evidence; no upstream issue/PR or product changes. Historical comparison pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff. Potential concurrent counting, timeout and attribution issues remain hypotheses until reproduced; do not infer framework defects from static inspection alone.

[Italiano](lab-54-native-testing.it.md)

[54A operator evidence](../evidence/2026-12-17-lab54a.md) · [Capability and correctness review](lab-54-capability-review.md). 54B candidate first; bounded read deferred to 54B2. Before every implementation inspect framework, contributor extensions and official regression tests.

[Lab 54 evidence index and collection workflow](../evidence/lab54/README.md). 54A and 54B operator-reported PASS (31 assertions), full provenance rerun pending.

## Concurrency campaign (MT01 / MT02 / MT03 / I1)

Promote 54H/I ahead of bulk Python conversion. [H1](../../labs/54h1-native-concurrent-assertions/README.md): direct shared assertions vs caller aggregation; [H2](../../labs/54h2-native-thread-modes/README.md): Run/RunWait with and without --multithread; [H3](../../labs/54h3-native-task-scaling/README.md): CPU task-pool scaling, debug correctness and isolated O2 benchmark. I1 compares 1/2/4/8 process batches over eight prebuilt suites, three rounds, isolated working directories and per-process HeapTrc. [Campaign script](../../scripts/lab54-mt-campaign.sh) runs them with color, provenance, wall timings, private raw logs and an analysis archive. Official pinned checkout only, no EP01 dependency. H1 is characterization, not proof of correctness. All new code NOT_RUN. Failure attribution/worker exceptions and broader suite coverage still open. Keep Python oracles until equivalence is demonstrated. 54D/54E remain next migration capabilities.

MT campaign initial run: [partial evidence](../evidence/lab54/mt01-initial-campaign/qualification.md). MT01 lost shared Check counter increments in 9/9 multiworker trials (3,243,825 of 4,300,000 intended direct calls overall); single-worker and caller aggregation controls passed. MT02 OFF 15/15 and HeapTrc PASS. Campaign aborted on an overly restrictive diagnostic line-prefix gate; parser corrected and fixture-verified, full rerun pending. MT02 ON, MT03 and I1 NOT_RUN. Worker failure attribution remains unqualified.

Complete MT campaign: [qualification report](../evidence/lab54/mt-complete-campaign/qualification.md). 101 executions, 100 HeapTrc gates, 11 builds. MT01 reproduced in 18/18 multiworker trials across two campaigns; 74.16% of 8.6M direct Check increments lost in aggregate. MT02 OFF/ON each 15/15. MT03 O2 median speedup 6.40x at 8 workers, 6.45x at 16; I1 2.38x with eight isolated processes (96/96 runs). Scope-limited evidence, no universal scaling or failure-counter guarantee. Next qualify worker error/exception and negative runner contracts before bulk Python migration. No Python removal.

## Expected-negative H4/H5/F campaign

Three independent fixtures, 28 processes, 27 HeapTrc gates and one external watchdog. MT04 audits 180 intentional failures over 45000 Check calls; MT05 distinguishes worker exception reporting and attribution; 54F qualifies the existing runner and lifecycle. [Script](../../scripts/lab54-negative-campaign.sh), blob bb456a956cf135736fa319eed8e42c43bccaa36b, bash -n and 28 mocked runs verified (not Pascal tests). CANDIDATE / NOT_RUN for FPC. No framework or positive-runner change; no Python removal.

Negative campaign complete: [qualification report](../evidence/lab54/negative-complete-campaign/qualification.md). 28 observations, 27 HeapTrc gates, 180/180 injected concurrent failures detected, all without method attribution; two unhandled worker exception scenarios ended with exit 0. Caller aggregation reported and attributed failures correctly. Runner rejected zero/unmatched and all intended failures. Next 54D/54E and contracts/mutation, then Python parity. All new archives directly under build/evidence/; no HOME output.

Downstream and MT patch qualification: [policy and frozen refs](mormot2-downstream-native-testing.md). [MT06](../../labs/54h6-native-task-context/README.md) + H1/H4/H5/F, 30 executions/profile, 29 HeapTrc, watchdog; script verified with mocked fixtures, Pascal compilation pending. No production adoption.

MT patch A/B complete: [report](../evidence/lab54/mtpatch-ab/qualification.md). 120 observations, 116 HeapTrc, 20 builds; exact counter, attributed failures, reported exceptions and cross-method reuse verified. Continue component migration after short positive regression; do not broaden research.
