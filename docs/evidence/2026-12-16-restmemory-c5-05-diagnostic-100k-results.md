# C5-05 — 100k diagnostic results (16 December 2026)

Archive RESTMEMORY-C5-05-DIAG-imyU3cYS.tar.xz SHA-256 `0556e962eb7992c616c9692e5de110b18a06ce7e9783ea715282d21a4bae294b` recomputed and matches supplied checksum. Exit 0. Framework `4d87dbe15ff43245251da0e01ec7e4176a8739ac`, baseline `4057ba7ec219c60e0e183d0115647e35c4698cb1`, R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`, lab `cfe442bca48a695571a8f29734ca2ce75be3622e`, runner blob `0baae72703170bf338772f12dcfc9fb9d96992aa` matches pinned runner. CPU2, amd-pstate-epp powersave unchanged.

Six debug probes / 9458 assertions / zero failures, six clean HeapTrc, both hardening modes 4566 assertions, 32 wire markers each and fault completion. All 30 fixed-mixed processes pass SQL oracle, 25 measured after warmup. All 35 diagnostic.tsv comparison rows independently recalculated from raw logs. First to last launch spans six seconds at 100k, excluding compilation and final process.

## Fixed-flush results

| Variant | Median us |
|---|---:|
| baseline | 1204 |
| R1 disabled | 1382 |
| C5-05 disabled | 1165 |
| R1 indexed | 277 |
| C5-05 indexed | 258 |

Paired median changes (not ratios of aggregate medians): R1 disabled vs base +13.574%; C5-05 disabled vs base +6.312% (2/5 faster, range -24.005% to +42.096%); candidate disabled vs R1 disabled -15.686% (4/5 faster, range -31.810% to +25.113%); candidate indexed vs R1 indexed -6.859% (5/5 faster); candidate indexed vs base -78.093% (5/5 faster). Candidate indexed combined fixed total vs base -68.788%; mixed total -47.749%. Disabled idle100 vs R1 +3.337% (1/5 faster), vs base +14.052%; indexed mixed total vs R1 +3.748%; indexed seed add vs R1 +2.036% (0/5 faster). No equivalence or regression-elimination claim. All three archived capture-symbols files empty; generated-code cause remains unverified.

## Disposition

Promising diagnostic, not qualification. Retain the candidate unchanged and run the already defined optional 1M fixed-only diagnostic (30 processes, same immutable runner `027c3b2c85eaacfc4b91bb82099c69e71bfa8aac`, argument 1000000). Prior C5-04 evidence shows median 6s between fixed-process launch and next launch at 1M (204 observable intervals, range 4–8s), not a runtime guarantee. Do not repeat realistic matrix. If disabled overhead remains material, inspect generated assembly/profile with suitable symbols, not another blind full campaign. Full correctness and any confirmatory qualification remain separate. C5-04 NOT_QUALIFIED is unchanged. No source or protocol changes, merge, upstream-ready claim or Heartbeat integration. Raw archives retained externally.
