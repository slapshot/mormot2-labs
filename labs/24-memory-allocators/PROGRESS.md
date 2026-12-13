# MM-REQUAL-01 gate ledger — 13 December 2026

[Italiano](PROGRESS.it.md) · [Measurement evidence](../../docs/evidence/2026-12-13-mm-requal-01.md)

All gates used laboratory base `7a00b56d495f390c2289b146ddc9ee4b5cccbb88` plus the campaign diff, FPC 3.2.5 and clean official mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff` on Omarchy.

| Gate | Result |
|---|---|
| M1 | PASS. Recovered Lab 24's historical matrix and CLI checks. Reviewed the exact upstream sources and verified each release manager through its link map and runtime addresses. Separate SERVER diagnostic controls detected one deliberate leak and produced a clean negative result. |
| M2 | PASS. Six native suites with 186 assertions, RTL debug HeapTrc, eight historical CLI checks, 48 matrix trials, two 200,000-item transfers and two sequential 600 s churn trials. Smoke passed independently. |
| M3 | PASS for Omarchy. The full private archive contains the bilingual evidence and reviewed diff and has a SHA-256 sidecar. The read-only Git directory leaves the commit to the operator. |

The Debian 13 repeat remains open pending an available host. Future SCALE-01 measurements need high-concurrency HTTP, an independent generator and a mixed stateful workload. The November Lab 24 and HTTP-BASE-01 results retain their original scope. [Qualification protocol](REQUALIFICATION.md) · [HTTP-BASE-01](../../docs/evidence/2026-12-13-http-base-01.md)
