# RESTMEMORY-01G-R5C — rejected deletion-only batch qualification

2026-12-12. Uploaded archive independently verified, SHA256 `d765974d13041f814a333171f895f349a22c692992657059bc9f643640476ac0`. Gate exit 0.

- Labs `66796d55674d671993ac4f1d86f3566a330ca2d1`.
- Original `d3eb95d0cfcc80f25f6093781800564858f46117`; local independent Patch B `e69013e03f20ef53db15f508befbf07a8710b33e`.
- FPC 3.2.5, Linux x86-64, SQLite 3.54.1 alt1 (source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`), library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`.
- Two independent full builds, 10 s wall time; sequential runtime phase 0 s at integer resolution. Both builds report 74 warnings and 110 notes (including a note about the test override's reduced visibility).

| Probe | Original passed/total | Patch B passed/total |
|---|---:|---:|
| Ordinary tracking | 11/11 | 11/11 |
| Rejected delete-only batch | 3/6 | 6/6 |

All four exit statuses and native assertion/failure counts match predictions; all four HeapTrc traces report zero unfreed blocks. 34 assertions executed.

The native test overrides EngineBatchSend to return 503 before executing SQL, with logging disabled and a seeded real SQLite in-memory target.

| Observable | Original | Patch B |
|---|---:|---:|
| Flush returned success | 1 | 0 |
| Exception raised | 0 | 0 |
| Injected batch calls | 0 | 1 |
| Rejected operations | 0 | 1 |
| Target rows | 1 | 1 |

Original skips submission entirely; the candidate attempts one operation, receives the injected error, returns False and raises no exception. The target row remains. This validates the complete candidate error path with logging disabled, not the causal necessity of the logging guard in isolation: the unmodified baseline never reaches this branch, and no guard-free candidate was tested. It does not demonstrate actual log emission, a SQL DELETE rejection, retention, retry, uncertain commit or concurrency guarantees. Patch B can be discussed separately from Patch A and the unresolved retry contract. R5 targeted and R5B extended regression already completed; full upstream regression not executed. No upstream submission. Raw logs remain private.
