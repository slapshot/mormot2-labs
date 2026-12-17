# EP01-A3 — Cross-stream callback isolation

17 December 2026. Operator-reported execution using the A3 command with pinned official bf51968f4862d197727495dcf264783830fbb0d8, candidate cd41c08c4739c78323f93633b87a573a036bd2fc and Labs f6e7a640bee742bb3a9994579213b60e7fbf21e6. Console outcome verified from supplied output; exact collector metadata and binary hashes still to be supplied. FPC 3.2.5, Linux x86_64; harness DEBUG/HeapTrc.

| Observation | Official | Candidate |
|---|---|---|
| Positive controls | PASS | PASS |
| Assertions | 40/40 | 40/40 |
| Failed assertions / cases | 0 / 0 | 0 / 0 |
| HeapTrc gate | PASS | PASS |
| Fault in stdout | SILENT_BOTH_STREAMS_INCOMPLETE | REPORTED_OTHER_STREAM_COMPLETE |
| Fault in stderr | SILENT_BOTH_STREAMS_INCOMPLETE | REPORTED_OTHER_STREAM_COMPLETE |
| Failed stream bytes | 5 | 5 |
| Opposite stream bytes | 0 | 5 |
| Post-fault calls | 0 | 0 |
| Child exit, marker, injected | 0, 1, 1 | 0, 1, 1 |
| WaitFor | returns 0 | EExternalProcessCallback |

The candidate passed the strict profile in both directions, including exact exception class and stream name. wait=-1 is the sentinel after an exception, not an observed timeout. The baseline PASS validates characterization only. Candidate internal duration 38.95 ms, not a benchmark. No full drain claim from these small writes. With A2, 106 successful assertions across both variants, not 106 distinct requirements. Next: A4 bounded large-volume fixture, then separate lifecycle coverage and official regressions. Patch frozen; no product adoption or upstream submission.
