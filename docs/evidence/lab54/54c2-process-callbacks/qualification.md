# Lab 54C2 — Callback exception characterization

Date: 2026-12-17. Operator-reported execution on Linux x86_64, FPC 3.2.5, DEBUG/HeapTrc. Candidate commit: e7bfa7755e60d53658b05d23e60496930850be0b. Actual compiled mORMot2 SHA and exact local HEAD are in collector metadata; not yet supplied in the console excerpt.

## Observed results

| Method | Assertions | Internal time |
|---|---:|---:|
| CallbackControl | 8 | 4.15 ms |
| CallbackExceptionProbe | 5 | 23.80 ms |

13/13 assertions, failed=0, cases_failed=0, harness PASS including HeapTrc, collector completed. Total internal run 28.06 ms. The positive control delivered all 11 bytes. The negative characterization reported:

```text
EP01_RESULT outcome=ZERO_WITH_TRUNCATED_OUTPUT wait=0 exit=0 captured_bytes=5 expected_bytes=11 marker=1 injected=1 wait_error=
```

The child received the ACK, successfully wrote SECOND according to its independent DONE marker, and exited zero. Only FIRST reached the callback observer; no exception reached the WaitFor caller. No claim that all bytes were lost at OS level: six bytes were not delivered to this observer. Harness PASS validates stimulus and classification, not the desirability of the framework behavior.

## Classification

EP-01: REPRODUCED_ONCE (operator-reported); API contract assessment OPEN. At reviewed upstream reference bf51968f4862d197727495dcf264783830fbb0d8, worker finally marks output EOF even on callback exceptions and WaitFor returns the child status. This can explain the observation, subject to confirming the actual compiled revision. An exception escaping a callback may be outside intended usage; this is not yet a confirmed upstream defect. Do not equate process exit status with successful callback processing. No product or upstream change.

## Next gate

Confirm exact mORMot2 SHA and source/working-tree state from local metadata. Repeat at least three independent fresh runs with the collector; preserve full outcome lines, control, assertion totals, exit status, marker and HeapTrc. Check same revision across runs. Compare with upstream regression and callback contract before classifying a defect or proposing a fix. In case of any other classification, retain the evidence and investigate; do not rewrite the probe to force the original outcome.

Potential caller policy: callback owns its error state, does not let exceptions escape, continues draining or explicitly supervises termination; caller checks callback status and expected output separately after the join. This is a proposed mitigation, not yet tested by this probe.

## EP01-A2 — controlled upstream/fork comparison, 2026-12-17

TEST_VERIFIED for the two-method characterization scope only, based on the operator's console output and evidence collector summaries. The earlier unpinned observation above remains historical. Both A/B runs used Labs e7bfa7755e60d53658b05d23e60496930850be0b, clean Labs and framework working trees, FPC 3.2.5, x86_64-linux, DEBUG, RTL memory manager and dynamic SQLite configuration.

| | A — official | B — candidate |
|---|---|---|
| Framework SHA | bf51968f4862d197727495dcf264783830fbb0d8 | cd41c08c4739c78323f93633b87a573a036bd2fc |
| Collector UTC start | 2026-12-17 17:08:33 | 2026-12-17 17:08:39 |
| Assertions | 13/13 | 13/13 |
| Failed assertions / cases | 0 / 0 | 0 / 0 |
| HeapTrc unfreed blocks / bytes | 0 / 0 | 0 / 0 |
| Harness exit | 0 | 0 |
| Build duration (single run) | 5.8 s | 5.7 s |
| Warnings / notes | 50 / 83 | 50 / 83 |
| Internal suite duration (single run) | 27.89 ms | 28.49 ms |

Executable SHA-256:
- A: ccf9db2fa3c78b7c4e630dfbdab8c9d155a7eeda2ebf516e5d7ee72c15444759
- B: 91303891050e85d8d606a43ddd7a844cf558ecaf1661507913590c047e8950e4

```text
A: EP01_RESULT outcome=ZERO_WITH_TRUNCATED_OUTPUT wait=0 exit=0 captured_bytes=5 expected_bytes=11 marker=1 injected=1 wait_error=
B: EP01_RESULT outcome=REPORTED_EXCEPTION wait=-1 exit=0 captured_bytes=5 expected_bytes=11 marker=1 injected=1 wait_error=EExternalProcessCallback
```

B's wait=-1 is the initial probe sentinel, not a measured timeout. The candidate reports a callback failure while preserving the original child exit code. Both observers still receive only five of eleven bytes in the injected-failure case; the child marker establishes completion of the second write, not delivery to the callback. Positive controls pass. This does not establish full drain under pipe pressure or other stream/lifecycle guarantees. The patch changes the exceptional WaitFor contract; upstream intent is still open. One controlled run per variant, no benchmark or security claim.

[Candidate patch](https://github.com/slapshot/mORMot2/commit/cd41c08c4739c78323f93633b87a573a036bd2fc): only core.os, +31/-4 lines. EP01-A3: qualify separate stdout/stderr callbacks, opposite-stream delivery after a fault, callback suppression and exact exception class with independent expected output; repeat A/B. EP01-A4: volume and lifecycle; A5: existing APIs and official regression; A6: repeat qualification and performance; A7: upstream proposal only after review/approval. No product pin change or upstream submission. Raw logs and binaries remain local under ignored build/; only this reviewed aggregate is versioned.
