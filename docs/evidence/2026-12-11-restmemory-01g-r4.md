# RESTMEMORY-01G-R4 — verified Patch A runtime qualification

2026-12-11. Both uploaded archive SHA256 values independently matched. First attempt (Labs 2627e1e) ended with exit 2 at CRLF whitespace validation before any build: `1ca45b728384fcbcf5b777057c83d6d9d46a3fd75f4eba799b04c6e34164408c`. Completed attempt: `13cb757cbede03530ec0a8a3bec85977358a6086bc4f02a093e71a1e5e504011`, gate exit 0.

## Provenance
- Labs: `fb812c66d95ee1db09f4292fd91cba2312ed6e84`.
- Clean upstream baseline: `d3eb95d0cfcc80f25f6093781800564858f46117`.
- Local candidate: `ad3397bdd48e189eb127f9c6aff8e6cb40887eb8` (not published upstream).
- FPC 3.2.5; Linux x86-64; dynamic SQLite 3.54.1 source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`; library SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`.
- Both builds succeeded, 74 warnings and 109 notes each, 9.0s and 9.4s. Distinct binary SHA256 values recorded. Raw logs and private paths not published.

## Results
| Probe | Original passed/total | Patch A passed/total |
|---|---:|---:|
| Ordinary tracking | 11/11 | 11/11 |
| Direct Add | 12/14 | 14/14 |
| Direct single-operation Batch | 12/14 | 14/14 |
| Last-row deletion | 3/6 | 3/6 |
| Failed flush and retry | 1/4 | 1/4 |
| Total | 39/49 | 43/49 |

All ten runs matched the expected pattern, including native exit status and SQLite source ID. All ten heap traces report zero unfreed blocks. The completed archive contains the actual single-hunk patch:
```diff
 if InternalExecute(sql, true, nil, nil, nil, PInt64(@result)) then
-  InternalUpdateEvent(oeAdd, TableModelIndex, result, SentData, nil, nil);
+  InternalUpdateEvent(oeAdd, TableModelIndex, result, SentData, nil, nil)
+else
+  result := 0;
```

| Rejected insertion | Original | Candidate |
|---|---|---|
| Automatic ID | 0 | 0 |
| Explicit ID | 42 | 0 |
| Duplicate explicit ID | 42 | 0 |
| Default single-op batch | status 200, Results[0]=42 | status 200, Results[0]=0 |
| Strict single-op batch | status 200, Results[0]=42 | status 666, no result |

SQL rejection and positive controls confirmed. The candidate corrects the observed forced-ID false-success and single-operation batch propagation defects. It does not fix TrackChangesAndFlush, which still reports successful failed flush and retry without persistence; last-row deletion also remains broken. No claim of multi-row rollback, general durability or full-framework regression. A/B tests are targeted; broader regression and a minimal upstream reproduction are still required. No upstream submission yet.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3).
