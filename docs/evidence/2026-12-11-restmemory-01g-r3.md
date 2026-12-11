# RESTMEMORY-01G-R3 — direct ORM Add reproduction (2026-12-11)

Labs `512743e2600cd660083ee711edd5a8e024515631`; mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; FPC 3.2.5 Linux x86-64; dynamic SQLite 3.54.1 source ID ending alt1. Archive SHA256 independently matched: `f9ad846ea1766ff36315a9290fdf9bb5e34858857f67a17bfffaf57068580e32`. Raw logs private.

Ordinary native regression 11/11, 3.29 ms, native HeapTrc gate PASS. Direct Add diagnostic 12/14, 34.48 ms, exit 1, 0 unfreed blocks.

| Case | Expected return | Actual return | SQL rows |
|---|---:|---:|---:|
| Trigger rejection, automatic ID | 0 | 0 | 0 |
| Trigger rejection, explicit ID | 0 | 42 | 0 |
| Duplicate explicit ID | 0 | 42 | 1 |

Raw SQL control raises SQLITE_CONSTRAINT (19), extended_errcode=1811. Both positive controls pass. Duplicate preserves original SQL payload. The defect is reproduced without TRestBatch or memory flush; forced-ID failure is the distinguishing factor. The source-supported cause is MainEngineAdd retaining the requested ID when InternalExecute returns false. Candidate patch and current-head runtime remain unverified.

Next R4: compare clean current-head `d3eb95d0cfcc80f25f6093781800564858f46117` with a local-only commit adding else result := 0 after the final InternalExecute conditional. Use isolated worktrees, unchanged runner guards, same SQLite build; run ordinary suite and all four probes. Retain the tombstone and retry failures as separate open questions. No upstream submission yet.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3).
