# Lab 54B2 — Descriptor probes qualification

17 December 2026. Operator-reported execution, FPC 3.2.5 x86_64 Linux DEBUG + HeapTrc. Candidate commit b54ccb25c9808723d1bd8f5b73f1294e80f898fa. Exact local revision and framework SHA available in local collector metadata, not supplied in console excerpt.

| Method | Assertions | Internal time |
|---|---:|---:|
| ExactAndShortRead | 7 | 106 us |
| SizeIsNotEof | 6 | 94 us |
| DescriptorIdentity | 5 | 138 us |
| NoFollowAndNonBlocking | 4 | 114 us |

4 methods, 22/22 assertions, failed=0, cases_failed=0, harness PASS including HeapTrc and collector success. Build 5.7 s (50 warnings, 88 notes not individually reviewed); total internal runner time 795 us. Observed FileReadAll short-read partial buffer, file growth after size observation, descriptor identity after rename, final symlink rejection and FIFO classification. Not a benchmark, production private-file qualification or concurrent stress test. Raw evidence kept locally; review summary before publication.
