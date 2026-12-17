# EP01-A6A — Repeated waits and primary child lifecycle

17 December 2026. TEST_VERIFIED for the recorded Linux x86_64 A/B scenario, from operator-supplied console and collector metadata. Labs 3328015e4ada4fda6ed9c34d4e8a3a8651f18d57; both Labs and framework trees clean, FPC 3.2.5, DEBUG, RTL, SQLite dynamic.

| Observation | Official | Candidate |
|---|---|---|
| Framework SHA | bf51968f4862d197727495dcf264783830fbb0d8 | cd41c08c4739c78323f93633b87a573a036bd2fc |
| UTC start | 17:44:20 | 17:44:26 |
| Assertions | 60/60 | 60/60 |
| Failed assertions / cases | 0 / 0 | 0 / 0 |
| HeapTrc unfreed blocks / bytes | 0 / 0 | 0 / 0 |
| Harness exit | 0 | 0 |
| Suite duration | 440.52 ms | 443.18 ms |
| Binary SHA-256 | a324ffbf500e0e3ab73f093749e6a8c61916a4a69d3ac8a482fc59b907a203d2 | c763f7600f94886829bb2f7f84b60f7685ecd9bc1573538da5b5338dfa1988d6 |

All four cases in both profiles: real initial timeout without exception, child active at timeout, release, natural child exit 7, no running child at completion and primary child no longer waitable after Free (independent POSIX waitpid/ECHILD check). Healthy control returns 7 in both completed waits and delivers FIRSTSECOND/OTHER. In the three fault cases the official worker does not reach the opposite callback and both completed waits return 7. The candidate delivers OTHER and raises EExternalProcessCallback on both completed waits, while ExitCode stays 7. In both dual-fault cases both injections occur on the same worker sequentially; the candidate reports stdout even if stderr failed first. That reporting priority is a limitation to review, not a normative API recommendation. Candidate completed/repeated=-1 are sentinels, not measured timeouts.

Cumulative A2–A6A: 1528 executed assertions (764 per variant), 0 failed, 12 HeapTrc gates passed. These are execution counts, not distinct requirements. No performance claim. Primary child lifecycle only: descendants, descriptors, blocked callbacks and other platforms remain outside scope. A6B repeats the frozen probes; A6C measures healthy-path performance separately. No framework change, product pin or upstream submission. Raw logs remain private.
