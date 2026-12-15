# SCALE-02 — Ledger / Registro

| Increment | State | Evidence |
|---|---|---|
| A native pull, single process, two DBs | LOCAL FUNCTIONAL PASS | [EN](../../docs/evidence/2026-12-14-scale-02a.md) · [IT](../../docs/evidence/2026-12-14-scale-02a.it.md) |
| B1 local lifecycle | PASS (42/42 new; A regression 56/56) | [EN](../../docs/evidence/2026-12-15-scale-02b1.md) · [IT](../../docs/evidence/2026-12-15-scale-02b1.it.md) |
| B1 mixed paging | FAIL (13/50 assertions failed) | same evidence |
| B1-R1 direct ORM reproduction, pin | FAIL reproduced: 22/368; limits 1/2 fail, 0/3 pass | [EN](../../docs/evidence/2026-12-15-scale-02b1-r1.md) · [IT](../../docs/evidence/2026-12-15-scale-02b1-r1.it.md) |
| B1-R1 selected upstream master `4bc5260` | FAIL reproduced: 22/368; limits 1/2 fail, 0/3 pass; native run + HeapTrc complete | [EN](../../docs/evidence/2026-12-15-scale-02b1-r1.md) · [IT](../../docs/evidence/2026-12-15-scale-02b1-r1.it.md) |
| B2 inter-process HTTP pull | TODO | — |
| B3 WebSocket push/reconnect | TODO | — |
| B4 freshness/readiness | TODO | — |
| C horizontal HTTP / HAProxy | TODO | — |
| D distributed resident read models | TODO | — |
| E service failover and HA boundaries | TODO | — |

Historical H1–H5 protocol retained in SPEC.md; the revised A–E sequencing is authoritative. H4 distributed analytics remains a distinct deferred experiment. Actual multi-VM capacity and infrastructure HA are not assumed. PASS limited to executed workstation gate. No repeat of SCALE-01 D5/D5E. The next correctness work is deferred by operator decision (2026-12-15); no SCALE-02 execution is scheduled while higher-priority projects are active. On resumption, start from the [ORM replication algorithm review](REPLICATION-ALGORITHM-REVIEW.md) / [IT](REPLICATION-ALGORITHM-REVIEW.it.md), isolate the same-revision chunk-boundary case and the Master read-snapshot hypothesis, then qualify a watermark-safe B1 fix. Keep B2 pending until paging correctness passes. Both pin and selected master are confirmed affected. No upstream patch submitted.


## Deferred source review — 2026-12-15

- [ORM replication algorithm review](REPLICATION-ALGORITHM-REVIEW.md) · [Italiano](REPLICATION-ALGORITHM-REVIEW.it.md).
- Static review only, against upstream mORMot2 2.4.18760 (bc7ee7c). It identifies a source-supported same-revision paging hazard and a separate, unproven Master read-snapshot race hypothesis.
- No new source changes, tests or benchmarks were made. The existing B1-R1 evidence remains unchanged and authoritative for executed results.
- SCALE-02 is deferred. B2 transport, push/reconnect, proxy, distributed read models and HA remain pending; do not treat them as started or qualified.
