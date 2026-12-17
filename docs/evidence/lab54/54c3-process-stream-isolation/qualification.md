# EP01-A3 — Cross-stream callback isolation

17 December 2026. Operator-reported execution using the A3 command with pinned official bf51968f4862d197727495dcf264783830fbb0d8, candidate cd41c08c4739c78323f93633b87a573a036bd2fc and Labs f6e7a640bee742bb3a9994579213b60e7fbf21e6. Console outcome and collector provenance verified from operator-supplied output; both working trees clean. FPC 3.2.5, Linux x86_64; harness DEBUG/HeapTrc.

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

## Collector provenance (confirmed)

Both runs: clean Labs f6e7a640bee742bb3a9994579213b60e7fbf21e6; clean pinned framework, FPC 3.2.5, x86_64-linux, DEBUG, RTL, SQLite dynamic; exit 0, 40/40 assertions, HeapTrc 0 unfreed blocks / 0 bytes each.

| Variant | UTC start | Binary SHA-256 |
|---|---|---|
| Official | 17:24:12 | 39c50f43a1570d03f33d5770827affe254c77a536df67e031fd9fe1e1844ff67 |
| Candidate | 17:24:18 | 05b99d3c26f781af788b773c645108558525e783daef850a24365f5307a5fc6e |

TEST_VERIFIED in the recorded A/B scope. Raw evidence remains private.
