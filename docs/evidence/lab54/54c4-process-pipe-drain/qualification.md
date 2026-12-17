# EP01-A4 — Bounded binary pipe drain

17 December 2026. TEST_VERIFIED for the recorded Linux x86_64 A/B scenario, from operator-supplied console and collector metadata. Labs 573270d0ece9efb6d29cc7830a0cb270206a8014, FPC 3.2.5, DEBUG, RTL memory manager, SQLite dynamic. All source working trees clean. Patch unchanged.

| Observation | Official | Candidate |
|---|---|---|
| Framework SHA | bf51968f4862d197727495dcf264783830fbb0d8 | cd41c08c4739c78323f93633b87a573a036bd2fc |
| UTC start | 17:28:20 | 17:28:37 |
| Assertions | 42/42 | 42/42 |
| Failed assertions / cases | 0 / 0 | 0 / 0 |
| HeapTrc unfreed blocks / bytes | 0 / 0 | 0 / 0 |
| Harness exit | 0 | 0 |
| Build duration (one run) | 5.8 s | 5.9 s |
| Warnings / notes | 50 / 83 | 50 / 83 |
| Suite duration (one run) | 10.12 s | 172.75 ms |
| Binary SHA-256 | 9e70b3c41a29bb5b0c61609309a3ad1af36d4a68d77d5d62c0e4c2f54d61cd29 | e9bc05ba49d5cf04fa2029764acff0661f090a1073a402ed88a8bd7b303f8485 |

Both 13-assertion positive controls pass in both variants. Each 8-assertion fault method reports the same profile for stdout and stderr:

```text
official: TIMEOUT_CHILD_CLEANED wait=-1 exit=-1 failed_stream_bytes=5 other_stream_bytes=0 post_fault_calls=0 marker=0 injected=1 running_before_cleanup=1 running_after_cleanup=0 cleanup_code=-9 cleanup_error= wait_error=
candidate: REPORTED_FULL_OPPOSITE_DRAIN wait=-1 exit=0 failed_stream_bytes=5 other_stream_bytes=2097152 post_fault_calls=0 marker=1 injected=1 running_before_cleanup=0 running_after_cleanup=0 cleanup_code=-1 cleanup_error= wait_error=EExternalProcessCallback
```

The official variant timed out with the synthetic child still running; the harness then terminated its owned process group and waited for the primary process. The candidate completed the peer naturally, delivered the exact opposite-stream binary fixture and reported the expected exception including stream name. No callback invocation after fault. The failed callback did not receive subsequent bytes, by design; the DONE marker proves both child writes completed, not delivery to that callback. The candidate wait=-1 and cleanup_code=-1 are initial sentinels, not timeout or cleanup observations. The observed behavior is consistent with backpressure after the original pump exits. No direct pipe-capacity measurement or independent descendant/FD audit. No general deadlock, security or performance claim: the official duration includes two deliberate 5 s deadlines.

Cumulative A2+A3+A4: 95 assertions per variant, 190 executions of assertions in total. Not 190 distinct requirements. Full lifecycle, repeated WaitFor, simultaneous callback faults, platform coverage and existing API regression remain open. Next A5: existing 54C and the official filtered regression; no modification to patch or product pins. Raw evidence private under build/.
