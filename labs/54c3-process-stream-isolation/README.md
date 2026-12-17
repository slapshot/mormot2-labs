# Lab 54C3 — EP01-A3 cross-stream callback isolation

TEST_VERIFIED in the recorded A/B scope; collector provenance confirmed. [Italiano](README.it.md).

The same source is compiled against the official baseline bf51968f4862d197727495dcf264783830fbb0d8 and the experimental candidate cd41c08c4739c78323f93633b87a573a036bd2fc. The patch is frozen. This is a separate suite, preserving the pinned 54C2 evidence.

A synthetic child writes FIRST to the selected stream, awaits ACK, writes SECOND to the selected stream and OTHER to the opposite stream, then writes an independent DONE marker and exits zero. The observer may raise only after ACK. Both callbacks run on the same pump; no arbitrary sleeps or assertions in callbacks. Observer state is read after process destruction joins. The marker establishes successful child writes, not observer delivery.

| Method | Assertions | Required observation |
|---|---:|---|
| StdoutControl | 11 | stdout FIRSTSECOND, stderr OTHER, wait=0 |
| StderrControl | 11 | stderr FIRSTSECOND, stdout OTHER, wait=0 |
| StdoutFailure | 9 | selected stream FIRST, expected profile below |
| StderrFailure | 9 | selected stream FIRST, expected profile below |

Total: 4 methods, 40 assertions. All cases require original child exit=0, ACK, independent marker, correct injection state, no duplicate internal buffering, and no subsequent failed-callback invocation.

| Fault observation | Official expected | Candidate expected |
|---|---|---|
| Opposite stream | empty | OTHER |
| WaitFor | returns 0 | raises EExternalProcessCallback |
| Exception identifies failing stream | n/a | stdout or stderr respectively |

The candidate may discard undelivered bytes on the failed stream; it must not silently report successful callback processing. The wait=-1 sentinel after a raised exception is not a timeout.

Set LAB_EP01_EXPECT=official or candidate for the explicit A/B gate. Default characterize accepts either known profile per direction so the general Labs suite remains usable on official upstream; it is not a strict candidate gate. Any other observation fails. Preserve both EP01_A3_RESULT lines and the collector metadata. A PASS on official validates characterization, not the desired isolation contract. The candidate message is checked for the stream name as well as the exact exception class.

Run using the existing evidence collector:
```bash
LAB_EP01_EXPECT=candidate bash scripts/lab54-evidence.sh run 54c3-process-stream-isolation
```

Limits: small bounded output only, one fault per process, no blocked callbacks, no large-volume drain proof or platform-general conclusion. Volume and lifecycle are EP01-A4. No product dependency or upstream submission.

[Observed A3 evidence](../../docs/evidence/lab54/54c3-process-stream-isolation/qualification.md): both profiles 40/40 and HeapTrc PASS; opposite stream delivered completely only in the candidate. Next: [54C4](../54c4-process-pipe-drain/README.md).
