# Lab 54C5 — EP01-A6A wait and lifecycle characterization

TEST_VERIFIED in the recorded A/B scope. Same frozen official bf51968f4862d197727495dcf264783830fbb0d8 and candidate cd41c08c4739c78323f93633b87a573a036bd2fc. No framework change.

A fixed shell peer emits FIRST on the selected stream, waits for an explicit release line, emits SECOND on the same stream and OTHER on the opposite stream, then exits 7. A manual-reset event observes the first callback before the initial 100 ms WaitFor; the child cannot finish until the caller releases stdin. An event signal is not itself proof the first exception has finished unwinding. The subsequent completed waits and joined observer establish the resulting behavior. No arbitrary sleeps, no assertions in callbacks.

| Method | Expected assertions |
|---|---:|
| TimeoutThenSuccess | 18 |
| TimeoutThenFault | 14 |
| BothFaultsStdoutFirst | 14 |
| BothFaultsStderrFirst | 14 |
| Total | 60 |

All cases require real initial timeout (no exception, still running), release, natural child exit 7, no running child at completion, no duplicate buffers, no callback repetition after failure and independent POSIX waitpid/ECHILD after Free. The check is primary-child reaping only, not a descendant or file-descriptor audit. An unexpected incomplete child is cleaned up and fails the gate.

The healthy control must deliver all output and return 7 twice, including WaitFor(0) after completed WaitFor. Under a single fault, official is expected to return 7 twice and deliver no opposite output; candidate raises the exact callback exception twice and delivers OTHER. Under dual faults, the candidate must observe both injections; the frozen implementation reports stdout priority even if stderr failed first. This is a characterization of the existing candidate's reporting policy, not necessarily the best final API. The two callbacks execute sequentially on one pump, not concurrently. The official variant cannot reach the second callback once its worker has exited.

Explicit LAB_EP01_EXPECT=official/candidate selects the independent expected profile; default characterize permits either known profile. Keep all four EP01_A6_RESULT lines and evidence collector summaries. Sentinel -1 after an exception is not a timeout. No benchmark or multiplatform/lifecycle-general claim. Later A6B: repeat existing probes and compare healthy-path performance separately.

[A6A qualification evidence](../../docs/evidence/lab54/54c5-process-wait-lifecycle/qualification.md). A6B uses the existing suites, with exact counts and strict profiles: see [repeatability script](../../scripts/lab54-ep01-repeat.sh).
