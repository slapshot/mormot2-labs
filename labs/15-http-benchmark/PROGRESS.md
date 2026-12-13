# HTTP-BASE-01 progress — 13 December 2026

| Gate | Result |
|---|---|
| P1 | PASS. Read-only history audit and direct source verification of the official upstream revision. |
| P2 | PASS. Shared runner, separate release allocator builds and 10 runner tests. |
| P3 | PASS. Native Lab 13 and upstream HTTP regressions, HeapTrc, Lab 13/14 wire oracles, Lab 14 stress smoke, final release smoke and all 50 measured release trials. |
| P4 | PASS for feature-branch consolidation. The initial sandbox index-lock blocker was resolved by operator commit and push at `cec93c2245e162305b4b0618e5b54a412e00b47e` after reviewed file verification. No merge to dev/main yet. |

The qualification ran with FPC 3.2.5 and clean official mORMot2 at `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`. The workspace was based on `62f11b564878d2f30bf38ad90e2c299bd4069901`, with the HTTP-BASE-01 changes in its working tree. Private evidence and the reviewed diff are in the `HTTP-BASE-01-*` campaign archive and SHA-256 sidecar under `build/evidence`.

```bash
python3 scripts/benchmark-http.py --lab both --profile smoke
python3 scripts/benchmark-http.py --lab both --profile full
```

Open items are integration into dev/main after review and investigating behavior outside the measured local workload. [MM-REQUAL-01](../24-memory-allocators/REQUALIFICATION.md) reopens allocator comparisons without invalidating this baseline. The historical allocator subprofiles, higher connection counts, and service-only timing remain outside this recovery's measured parity.

[English evidence](../../docs/evidence/2026-12-13-http-base-01.md) · [Evidenze in italiano](../../docs/evidence/2026-12-13-http-base-01.it.md)
