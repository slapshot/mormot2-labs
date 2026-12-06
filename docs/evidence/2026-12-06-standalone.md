# First standalone qualification — 6 December 2026

Qualified revision: `b18511cdaaa64e30104c70ac3a786df28a310558`. FPC 3.2.5, Linux x86_64 (Arch/Omarchy), mORMot2 2.4.18232, pin `ead6470c0c4abba78c11ca8bc157e5cfee804972`; framework source checkout clean according to the operator's check.

| Gate | Result |
|---|---:|
| Program builds | 60/60 |
| Native suites | 51/51 |
| Assertions | 18,926 |
| Failed assertions | 0 |
| HeapTrc | 51/51 |
| External tests, Labs 30 and 31 | 9/9 |
| External test duration | 0.447 s |

Source: operator-supplied console output and summary. Build initially stopped at Lab 30B; the Run naming collision was fixed at the revision above and compilation resumed through the final program. This was not a single clean rebuild. Binary digests and original HeapTrc reports were not independently collected. No raw log, username, hostname or personal path is published. This is not a release benchmark or Debian qualification. Later harness additions are outside this result.
