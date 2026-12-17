# Lab 54C2 — Process callback failure characterization

TEST_VERIFIED for the recorded 54C2 A/B scope; broader candidate qualification remains open. [Italiano](README.it.md).

EP-01: at reference bf51968f4862d197727495dcf264783830fbb0d8, [worker Execute](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L14013-L14029) sets fOutputEof in finally even after an output callback raises; [DoOutput](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L14158-L14186) invokes callback; [WaitFor](https://github.com/synopse/mORMot2/blob/bf51968f4862d197727495dcf264783830fbb0d8/src/core/mormot.core.os.pas#L14349-L14368) returns child status after EOF. This may lose later output without explicit error propagation. Not yet a confirmed defect; callback exceptions may be outside intended usage.

The shell child emits FIRST, waits for ACK, emits SECOND, writes a separate DONE marker and exits zero. The marker is independent of the output pump. Callback accumulates chunks and sends ACK, optionally raises once immediately afterward. No sleeps, no assertions in worker, no shared fields read until P.Free joins worker. The positive control also verifies callback Boolean result is ignored and callback output is not buffered. Synthetic fixed command only; marker is a separate argument in the private run directory. Five-second WaitFor, existing outer watchdog. No blocking callback or orphan-child probe in this increment.

| Method | Assertions |
|---|---:|
| CallbackControl | 8 |
| CallbackExceptionProbe | 5 |
| Total | 13 |

EP01_RESULT reports ZERO_WITH_TRUNCATED_OUTPUT (observed risk), REPORTED_EXCEPTION, NONZERO_OR_TIMEOUT, FULL_OUTPUT or UNEXPECTED. A PASS means the probe ran with valid stimulus and classifiable outcome, not that every framework behavior is acceptable. Preserve the line and exact compiled revision. A nonzero/timeout observation is not automatically proof of explicit callback exception propagation. Repeat and compare revisions before reporting upstream. No product dependency change.

Gate: two methods, 13 assertions, no failures, exit 0, HeapTrc zero and collector evidence. `bash scripts/lab54-evidence.sh run 54c2-process-callbacks`.

[EP01-A2 evidence](../../docs/evidence/lab54/54c2-process-callbacks/qualification.md): official bf51968f vs candidate cd41c08c, 13/13 each, zero HeapTrc blocks; explicit EExternalProcessCallback observed only in candidate. Next: cross-stream regression, then volume/lifecycle. No product adoption.
