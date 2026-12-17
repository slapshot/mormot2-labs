# Lab 54H1 — Concurrent assertion counting (MT01)

Frozen official baseline bf51968f4862d197727495dcf264783830fbb0d8. No EP01 patch dependency. CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64.

One-worker control, 8-worker aggregation control, then 2/4/8 shared-instance workers across three trials (100000 iterations per worker). RunTasks/WaitTasks use the actual shared pool. The barrier separates submission bookkeeping from worker assertions. Per-worker independent counts and arithmetic results are checked after join. Subtract the two runner assertions from the observed framework count. Eleven records, 4,300,000 intended direct worker Check calls in total. Default characterization permits either exact or lost increments in multiworker runs; single-worker count must be exact. LAB_MT01_STRICT=1 requires exact counts everywhere. A characterization PASS is not a thread-safety claim. Release-to-join time is diagnostic, not a benchmark. Failure attribution and exception propagation remain separate.

Observed initial campaign: [MT01 evidence](../../docs/evidence/lab54/mt01-initial-campaign/qualification.md). Nine of nine multiworker direct trials lost counter increments; single-worker and caller aggregation controls passed. Characterization verified, strict count correctness not satisfied. No failure-counter claim.

MT01 characterization reproduced in 18/18 multiworker trials across both campaigns; aggregate lost increment rate 74.16%. Strict count correctness remains unsatisfied. [Complete campaign / Campagna completa](../../docs/evidence/lab54/mt-complete-campaign/qualification.md).
