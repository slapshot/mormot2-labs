# Lab 54C — External process qualification

17 December 2026. Operator-reported execution, FPC 3.2.5 x86_64 Linux DEBUG + HeapTrc. Candidate commit d30705260ee2cc8070369796860462bb5689e17a. Actual compiled mORMot2 SHA is in local collector metadata, not in supplied excerpt.

| Method | Assertions | Internal time |
|---|---:|---:|
| ExitAndSeparateStreams | 13 | 4 ms |
| LiteralArguments | 3 | 4.87 ms |
| BinaryStdin | 5 | 2.35 ms |
| TimeoutAndKill | 5 | 108.98 ms |
| InvalidExecutable | 4 | 705 us |
| ChildWorkingDirectory | 4 | 4.48 ms |

6 methods, 34/34 assertions, failed=0, cases_failed=0, harness PASS including HeapTrc, collector completed. Total internal runner time 125.60 ms includes intentional 100 ms timeout. Exact 256 KiB binary transfer, literal argv, independent stdout/stderr, exit status, timeout and kill, invalid executable, working directory. Not a performance benchmark or full product parity claim. Retain raw local logs.
