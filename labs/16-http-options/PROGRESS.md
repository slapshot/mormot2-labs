# Lab 16 progress — 13 December 2026

See the [HTTP-BASE-01 ledger](../15-http-benchmark/PROGRESS.md) for shared gate outcomes, revision-specific evidence and the rerun commands.

Lab 16 ran ten screening trials and twelve confirmations with four async workers. The effective affinity masks confirmed the thread pinning option. Screening selected `nostats` with both allocators. Its confirmation ranges overlap their respective baselines. A reproducible CPU benefit from `smooth` remains an open measurement question.

[English evidence](../../docs/evidence/2026-12-13-http-base-01.md) · [Evidenze in italiano](../../docs/evidence/2026-12-13-http-base-01.it.md)
