# Lab 54H6 — Scheduled task context (MT06)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64. This is an expected-negative fixture, not a positive test suite.

The first method schedules two workers (forced background and shared pool) and returns while both are blocked on a barrier. The second method releases and joins them, then records its own failure and schedules two fresh workers. Exactly five unique intentional failures must be recorded. Atomic profiles require exactly 12 total assertions; the official profile characterizes the concurrent counter.

For the context/reporting profiles, late failures must identify AFirstSchedule (submission method), fresh failures and the caller failure must identify BReleaseAndReuse. The official and atomic-only profiles expect empty worker attribution, but a correctly named caller failure. The persistent pool may choose a different worker for the next task: thread IDs are evidence, not a guarantee of actual thread reuse. The test does not qualify every queue, timeout, nested scheduling or teardown scenario.

Run scripts/lab54-mt-patch-qualification.sh with one of official, atomic, context, reporting and the matching pinned checkout. Do not register this fixture in the positive-only native manifest. No production changes.
