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
