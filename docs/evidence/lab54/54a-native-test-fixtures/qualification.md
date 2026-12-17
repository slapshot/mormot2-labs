# Lab 54A — Native fixtures qualification

17 December 2026. Operator-reported execution, FPC 3.2.5 x86_64 Linux DEBUG + HeapTrc. Source: 9690c23fa31cca7389a2f056da1b68eda09377dc. Actual framework SHA not supplied in excerpt.

| Method | Assertions |
|---|---:|
| StartsEmpty | 3 |
| RejectsAtLimit | 6 |
| RejectsInvalidCapacity | 2 |

3 methods, 11/11 assertions, 0 failed, 0 cases_failed, harness PASS including HeapTrc. Initial build 5.7 s, internal run 63 us; second run with color script at 837c09f80f785c4834b78deb0cfce14a36913dfa confirmed same counts and colors, 122 us. No performance comparison. [Original aggregate evidence](../../2026-12-17-lab54a.md). Re-run with evidence collector for complete provenance.
