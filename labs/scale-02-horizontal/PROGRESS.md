# SCALE-02 — Ledger / Registro

| Increment | State | Evidence |
|---|---|---|
| A native pull, single process, two DBs | LOCAL FUNCTIONAL PASS | [EN](../../docs/evidence/2026-12-14-scale-02a.md) · [IT](../../docs/evidence/2026-12-14-scale-02a.it.md) |
| B1 local lifecycle and mixed paging | CANDIDATE / NOT RUN | [EN](B1.md) · [IT](B1.it.md) |
| B2 inter-process HTTP pull | TODO | — |
| B3 WebSocket push/reconnect | TODO | — |
| B4 freshness/readiness | TODO | — |
| C horizontal HTTP / HAProxy | TODO | — |
| D distributed resident read models | TODO | — |
| E service failover and HA boundaries | TODO | — |

Historical H1–H5 protocol retained in SPEC.md; the revised A–E sequencing is authoritative. H4 distributed analytics remains a distinct deferred experiment. Actual multi-VM capacity and infrastructure HA are not assumed. PASS limited to executed workstation gate. No repeat of SCALE-01 D5/D5E. Next: B1 local lifecycle and bounded mixed paging; transport and reconnect follow separately.
