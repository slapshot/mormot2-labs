# Lab 53 — Native testing framework qualification

Date: 2026-12-17. Status: SOURCE_REVIEW_PARTIAL / NOT_RUN.
Base Labs revision: ddef66a3fd82689953d3a9d405397b83c95f2f59.
Upstream reference: bf51968f4862d197727495dcf264783830fbb0d8.
Historical comparison reference: 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff.
[Italiano](lab-53-native-testing.it.md)

## Scope and evidence

Qualify the existing mORMot2 test framework before extending test infrastructure. Preserve existing suites, use independent expected values, distinguish source inspection from executable evidence. No product dependency changes. The dev index ends at Lab 44; the roadmap reserves numbers through 52, so Lab 53 is proposed for this family. Confirm against the actual tree before implementation.

Source: [mormot.core.test.pas at upstream reference](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.test.pas).
- L793–831 and L1611–1714: class instance reused across published methods; Setup, Prepare, MethodSetup, MethodCleanUp, CleanUp. CleanUp is invoked before normal disposal and again in destructor; MethodSetup precedes its try/finally. Qualify hook counts and exception paths; fixtures must not assume fresh instances or one cleanup call.
- L858–869, L1243–1259: ordinary assertion increments lack explicit synchronization; failure registration is locked. Same pattern at historical reference L855–866. Hypothesis: concurrent assertions on one case may lose total increments. Not a confirmed runtime bug.
- L1152–1241, L1382–1403, L1554–1714: published methods and classes are invoked serially; Run chooses direct/background execution; RunTasks uses a lazily created shared pool with nominal 16 threads adjusted by ThreadCountAdjust, independently of MultiThread. Count is task count, not worker count.
- L1152–1159, L1504–1523: background attribution uses thread-local method information; test pooled and dedicated worker attribution independently.
- L1540–1553, L1657–1766: substring filter; exceptions may increment FailedCount without incrementing AssertionsFailed; success depends on FailedCount. Zero execution and failure attribution require negative probes. Run sets ExitCode on failure; RunAsConsole delegates to Run.
- L1681–1687: automatic pool wait discards its Boolean result. Qualify timeout, teardown and ownership, do not assume cancellation.
- [Official regression runner](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/test/mormot2tests.dpr#L94-L198).
- [Official deterministic lock tests](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/test/test.core.threads.pas#L511-L590): events, RunTask/RunTasks, WaitTasks, independent worker statistics.
- [Three Locks To Rule Them All](https://synopse.info/forum/viewtopic.php?pid=36599): historical discussion about lock contention, not proof of current test semantics.
- [RunWait timer fix](https://github.com/synopse/mORMot2/commit/ddf025a0164278e6a7fc66862c8196dfd105c03a): review revision inclusion locally.

Existing lab.native.runner.pas already checks Run, positive assertion count, AssertionsFailed, FailedCount and exit status. Preserve it; it does not itself prove all intended methods were executed. Existing testing-native covers JSON, ORM and rollback. Reuse Labs 18–20, 24, 28, 29, 37; inspect actual sources before adding overlapping probes.

## Campaign (acceptance criteria before implementation)

| Increment | Contract / acceptance |
|---|---|
| 53A Architecture | Exact lifecycle trace, registration/RTTI/filter behavior, class/method counts, assertion inventory and source UML. |
| 53C Concurrency | Thread IDs, event-based overlap, serial method/class entry, direct/background and pool modes; report actual workers versus submitted tasks. |
| 53D Assertion correctness | Unique task IDs and independent completed-operation counts; exact total and failure deltas (include scheduling/wait assertions separately); compare direct worker assertions vs post-join checks; 1/2/4/8/16 tasks/workers where controllable. |
| 53E Negative runner probes | Deliberate failure, worker exception, empty/missing/ambiguous filter, setup/cleanup failures, timeout, signal, exit status; distinguish expected probe failure from campaign failure; external hard deadline. |
| 53B Oracles | Independent vectors, contract boundaries, fake clock and intentionally incorrect implementation detected. |
| 53F Lifecycle | Repeat execution; prove joined workers before fixture disposal, inspect HeapTrc, OS handles, threads, orphan processes. |
| 53G Isolation | Compare internal tasks with independent process scheduling; private temporary directories, ports, DBs and logs. |
| 53H Performance | Release measurements separated from debug/HeapTrc; wall/CPU time, throughput, speedup, resource use and repeatability. |
| 53I Mutation | Synthetic known-contract mutants classified KILLED/SURVIVED/EQUIVALENT/INVALID/NOT_RUN. |
| 53J Playbook | Native-first guidance tied to verified revisions, requirements traceability and residual risks. |

Execution order A → C → D → E, then remaining increments. First implement A only. Preserve existing build/test scripts and native-suites registry. Use external supervision only for real process boundary/exit/timeout/resource checks and independent oracles. No arbitrary sleeps as synchronization. Do not equate pool completion with successful task execution.

Gate: exact revision, compiler, flags, selected methods, expected and actual assertion totals, failure records, exit code, logs, HeapTrc and independent oracle. Negative probe must fail for expected reason; no PASS for zero execution. Use temporary synthetic fixtures; public aggregate evidence only. Run locally on the two references without changing product pins. No benchmark or test result is claimed here.

Open: inspect full pool exception path, OS/RTTI/log dependencies, historical diff and official examples; verify local working tree and library availability. Full inventory reconciliation and literature review pending. No upstream issue or PR without owner approval.
