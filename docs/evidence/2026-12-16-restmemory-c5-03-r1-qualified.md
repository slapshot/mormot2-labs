# C5-03-R1 — correctness gate PASS (Omarchy, 16 December 2026)

Evidence archive `RESTMEMORY-C5-03-jfu99Vk9.tar.xz`, SHA-256 `a4a3df61c2b6a29151dcd044387f68eb64ff01d7f42b56309cc9fafcf320a96a` independently recomputed and matched supplied checksum. Raw archive retained externally, not committed. Gate exit 0; FULL=0; C5-04 NOT RUN. Preserve [first failed attempt and R1 hypothesis](2026-12-16-restmemory-c5-03-r1.md).

## Immutable inputs

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`.
- Hardened R1: `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`.
- Lab: `cfe442bca48a695571a8f29734ca2ce75be3622e`.
- Protocol: `4e72bf9364dfab9a835e7c187058db0e2711b6bd`.
- Runner: `40df8bd8aad0ca6a836f019ecb5d21b930c89f5e`, SHA-256 `f52c6c42cf8cad5e718e97675227034578cbca4baea58bdadf08ae668ca8efe4`.
- Archived runner, protocol, analyzer Git blob hashes match the respective frozen repository files: `a85b6c19f94315a87bfa13e56335bf654b9509b4`, `febbb49fc7f7d02e81746a988b31a56e87092c4d`, `c2fc723b437131a0504a4a3a7d7b008295f59954`. Selection blob `f0efb5d276d3f842179c5e60b7f5cd20d3c9ac5d`; analyzer SHA-256 `020a5dabd0f8b62079ec53682fc23d2a31be682529b4488f09cb04ac9ca76189`.
- Omarchy Linux 7.3.6-17, Ryzen 9 6900HX, FPC 3.2.5, Lazarus 4.8, RTL allocator, dynamic SQLite 3.54.1 alt1 (source ID 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1), OpenSSL 4.1.1.

## Native results

| Profile | Mode | Probes | Assertions | Failed |
|---|---|---:|---:|---:|
| benchmark | disabled | 14 | 4956 | 0 |
| benchmark | indexed | 16 | 5068 | 0 |
| debug | disabled | 14 | 4993 | 0 |
| debug | indexed | 16 | 5105 | 0 |
| Total | | 60 | 20122 | 0 |

All 60 logs and native.tsv inspected. All 30 HeapTrc reports show zero unfreed blocks / zero bytes. Both debug hardening suites report 4566 assertions and C503_FAULTS completed. The 32 C503_WIRE markers in each hardening run match across all four configurations; two indexed C5-index runs add three C5_WIRE_MATCH markers each (134 successful comparison markers total). Actual payloads are not included in the archive; equality is reported by the native tests.

The formerly failing debug disabled run now allocates and frees 41990 blocks, versus 42000 allocations and 41990 frees before R1, with the same 4566 assertions. This strongly confirms the diagnosed FPC exception-object leak; the teardown AV did not recur. No symbolic backtrace for the old AV was supplied, so its precise instruction-level cause is not independently established.

## Official headless regressions

| Variant | Groups | Assertions | Failed | Exit |
|---|---:|---:|---:|---:|
| official | 21 | 211807867 | 0 | 0 |
| hardened | 21 | 211555142 | 0 | 0 |

Identical group names and order. Both report 1m02 elapsed, not a performance comparison. The count difference is not treated as an equivalence or regression proof; the runner reconciles each run's group totals and checks identical group coverage. Correctness gate verdict PASS.

## Next gate

Execute the unchanged runner with `--with-c5-04`. Repeat the correctness prerequisite and collect the full pre-registered 1230-process design (1200 measured), 408 primary budgets, all five deterministic replay reports and environment records. No timing data collected in this archive. No change to candidate, thresholds, protocol, workload or sample size. No merge, upstream submission or Heartbeat integration. Scope of this qualification: tested Linux/FPC/SQLite configuration and specified native and official regressions; no universal correctness claim.
