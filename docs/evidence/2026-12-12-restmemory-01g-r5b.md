# RESTMEMORY-01G-R5B — verified extended Patch B regression

2026-12-12. Archive SHA256 independently matched:
`b4011bc45cbf1d2eea3c13b3610d9d0b03eb62e660c7f0775bcc7353bfe45f8b`.

Labs `1acaea0483796c02e3ad4733b9ac56346cd63c1a`, original `d3eb95d0cfcc80f25f6093781800564858f46117`, local independent Patch B `e69013e03f20ef53db15f508befbf07a8710b33e`. FPC 3.2.5; SQLite library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`. Eight build workers, one runtime worker.

| Measurement | Original | Patch B | Total |
|---|---:|---:|---:|
| Native suites passed | 15/15 | 15/15 | 30/30 |
| Assertions | 499 | 499 | 998 |
| HeapTrc zero unfreed blocks | 15/15 | 15/15 | 30/30 |
| Build wall seconds | 25 | 25 | 50 |
| Runtime/check wall seconds (integer resolution) | 1 | 0 | 1 |

All per-suite assertion counts match; all exit codes zero; gate exit 0. Thirty build logs and thirty heap traces. No detected regressions in selected ORM, transactions, SQLite persistence, caching, batching, backup and RESTMemory suites. Not the complete upstream test suite.

R5C candidate (NOT RUN): a native TRestOrmServerDB subclass overrides EngineBatchSend to return 503 before SQL execution, with logging disabled and a seeded real SQLite database. Original expected 3/6, Patch B 6/6; ordinary 11/11 each. It exercises error return and absence of exception for a rejected deletion-only batch, not retention or retry. Reuse the qualified framework worktrees; create separate Labs worktrees for the new native test revision. No upstream submission yet.
