# EP01-A5-R1 — Existing process API regression

17 December 2026. Operator-supplied console evidence: both pinned framework variants built and passed the existing Labs 54C and official TTestCoreBase._TExecutableCommandLine regression (DoRunRedirect and DoTExternalProcess). FPC 3.2.5, Linux x86_64, DEBUG, RTL/HeapTrc, dynamic SQLite. The A5-R1 command verified clean tracked source trees and framework SHAs before compilation; collector summaries for 54C and exact Labs HEAD not included in the supplied excerpt. The official regression executables are identified below by reported SHA-256.

| Observation | Official bf51968f4862d197727495dcf264783830fbb0d8 | Candidate cd41c08c4739c78323f93633b87a573a036bd2fc |
|---|---|---|
| Lab 54C | 34/34, HeapTrc PASS | 34/34, HeapTrc PASS |
| Official filtered regression | 575/575 | 575/575 |
| Official HeapTrc unfreed blocks / bytes | 0 / 0 | 0 / 0 |
| Compilation | 776006 lines, 21.8 s | 776033 lines, 21.7 s |
| Warnings / notes | 140 / 1620 | 140 / 1620 |
| RunRedirect | 1.53 s | 1.53 s |
| TExternalProcess | 1.28 s | 1.27 s |
| Official suite duration | 2.81 s | 2.81 s |
| Official binary SHA-256 | 1b4f4f392b50c592a5640434c789b82afea8e5793a5c7cf82a63b265825ab2f7 | bdebce31fcc89ddbe2ab888ab79fbb06e1e388646ec3454ddb3fae3717a1803d |

A5 initially failed to compile because our command omitted src/tools/ecc and src/tools/jop; R1 adds them. No framework change was needed. R1 also disabled terminal colors explicitly; future runs should reuse the Labs pseudo-terminal policy (LAB_TEST_COLOR=always) and retain raw ANSI plus sanitized text. No regression found in tested APIs; full upstream suite not executed (Oracle and unrelated tests excluded). One run per variant, no performance claim. Cumulative A2 through A5: 1408 executed assertions, 0 failures, not distinct requirements. A6 remains open: repeated WaitFor, simultaneous callback failure semantics, lifecycle scope, repeated runs and representative performance measurements; platform coverage limited to Linux/FPC. No product adoption or upstream submission. Raw evidence stays local.
