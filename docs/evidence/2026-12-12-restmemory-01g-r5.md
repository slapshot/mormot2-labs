# RESTMEMORY-01G-R5 — Patch B targeted A/B evidence

2026-12-12. Archive SHA256 independently matched:
`baf997c7ebb8d68aaf499239b3e02285df84a3dac9615d5b67cc6db4efe76622`.

- Labs: `b518e068291ddcd1dd98fcb2dc3335b5b18fefa9`.
- Baseline: `d3eb95d0cfcc80f25f6093781800564858f46117`.
- Independent local Patch B: `dd9a131a4abcbb3c3c2d620c5bef0ad52eb4c91f`.
- FPC 3.2.5, Linux x86-64, SQLite 3.54.1 alt1; library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`.
- Two full builds in parallel: 10 s wall time; sequential probes and checks: 1 s wall time (integer resolution).
- All twelve heap reports have zero unfreed blocks.

| Probe | Original passed/total | Patch B passed/total |
|---|---:|---:|
| Ordinary tracking | 11/11 | 11/11 |
| Last-row deletion | 3/6 | 6/6 |
| Empty deletion lifecycle | 13/17 | 17/17 |
| Direct Add | 12/14 | 12/14 |
| Single-operation Batch | 12/14 | 12/14 |
| Failed flush/retry | 1/4 | 1/4 |
| Total | 52/66 | 59/66 |

All native assertion counts, failure counts and exit codes match the predicted matrix. The original source reports success despite one remaining target row for a sole delete and three for multiple deletes. Candidate reports success and zero target rows in both scenarios. Repeated flush and exact repopulated payload assertions pass. Patch A is not included; its original defects remain, as does retry.

**Gate status: exit 1, not a formal PASS.** Both empty-deletion probe logs contain one intact SQLite source-ID line and another split by native console reporting. The exact-source-ID parser therefore flags both probes UNEXPECTED. Other ten verdicts are as expected. Actual native empty-deletion exits are 1 (four failed assertions) and 0 (none). The partial source-ID text and its trailing continuation match the expected value, but this manual observation is not a substitute for the gate. The source change adds Flush(Output) after provenance logging; rerun required. No relaxation of the parser or other qualification criteria.

The patch includes an empty-array traversal safeguard and a fallback for a nil logging interface. Successful deletion probes do not qualify the error-logging branch, concurrent mutation, uncertain commit or retry retention. Extended regression is still pending. No upstream submission. Raw logs remain private.

## R5 rerun — formal PASS

Verified archive SHA256 `cd7e4d73e6fa8f7fe135226940b6d43bca0c3495120b3fd2ce390d6a361b91be`. Labs `1acaea0483796c02e3ad4733b9ac56346cd63c1a`, baseline unchanged, independent local candidate `e69013e03f20ef53db15f508befbf07a8710b33e`. Gate exit 0. All twelve native outcomes and 132 assertion counts match the above matrix; all 12 heap reports have zero unfreed blocks; all source-ID lines intact and matching the expected value. Original sole/multiple deletion leaves 1/3 rows; candidate leaves 0/0. Two full concurrent builds 10 s; runtime phase recorded 0 s at integer resolution. The three-hunk framework diff is unchanged in substance. R5B extended native regression pending (eight workers, independent original/candidate Labs checkouts; sequential runtime). Error-logging fallback remains untested by these successful-delete probes; failed-flush retention and concurrency guarantees are not established. No upstream submission.
