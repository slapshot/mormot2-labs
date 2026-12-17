# Lab 54B — Native filesystem qualification

17 December 2026. Operator-reported execution, FPC 3.2.5 x86_64 Linux DEBUG + HeapTrc. Candidate commit c5ee48e86ec9adf683802846d26b8251b3902db1; actual local HEAD and framework SHA omitted from excerpt.

| Method | Assertions | Internal time |
|---|---:|---:|
| BinaryFile | 5 | 145 us |
| EmptyAndMissing | 4 | 84 us |
| PrivatePermissions | 4 | 107 us |
| LinkAndSpecialTypes | 7 | 179 us |

4 methods, 20/20 assertions, failed=0, cases_failed=0, harness PASS including HeapTrc. Build 5.9 s (50 warnings, 84 notes not individually reviewed); total internal runner time 920 us. Confirms observed fixture/API behavior on this run. Residual directory check and exact upstream pin not in supplied excerpt. No benchmark or Agent migration claim. Re-run with evidence collector for complete provenance.
