# Forum follow-up — draft, not posted

Thanks, Arnaud, for the fix and for clarifying the intended best-effort semantics of TrackChangesAndFlush.

We continued the performance investigation separately from the correctness/recovery experiments. Our earlier C4 work separated capture, transmission and completion; C5 explored a bounded stable-ID dirty index, and C5-05 moved the traversal choice outside the hot loops. We then implemented an independent opt-in prototype directly on your fix (fdf0c21f9), without importing our recovery/replay mechanism. It retains your batch result validation and uses the existing ID hash lookup, resolving dirty IDs to current slots and falling back to the original contiguous scans for dense workloads.

In the last diagnostic, at 100,000 rows with 100 dirty records (four measured paired repetitions, warmup excluded), the corrected upstream versus the prototype produced these median times:

- Mutation: 93 vs 139.5 us.
- Flush: 829 vs 206.5 us.
- Mutation plus flush: 920 vs 346 us.
- Mixed workload: 3586 vs 2179.5 us.

The median paired changes were +50.1%, -76.2%, -63.7% and -40.4% respectively. The focused native tests and the official default-disabled suite passed, but the mutation overhead remains too high for our intended target. The indexed prototype also currently supports only the plain storage class without unique fields. These are exploratory measurements, not general performance guarantees or a production-ready patch.

We are stopping this investigation here for now rather than adding more complexity. The results may still be useful if sparse-flush performance becomes a concrete requirement.

Source comparison: https://github.com/slapshot/mORMot2/compare/fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8...19f24d596f5e9facca78e68beee236c8e4720c1f

Results and reproducible samples: https://github.com/slapshot/mormot2-labs/blob/feature/lab-restmemory-updi-02/docs/evidence/2026-12-17-restmemory-updi-02-results.md

Thanks again for the feedback and for integrating the original correctness fix.
