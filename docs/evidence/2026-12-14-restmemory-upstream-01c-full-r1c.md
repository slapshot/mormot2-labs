# RESTMEMORY-UPSTREAM-01C-FULL-R1C — PASS

14 December 2026 · [Italian summary](2026-12-14-restmemory-upstream-01c-full-r1c.it.md).

The same two FULL-R1B executables were physically copied to short runtime paths, without recompilation or source modifications. Four real AF_UNIX bind/listen preflight checks passed (path lengths 51–67 bytes). Original and runtime manifests have identical SHA-256 per variant. The prior five failures in each Multi thread process group disappeared; this establishes short runtime paths as an effective remedy for the observed socket-path blocker.

| Check | Official | C3 |
|---|---:|---:|
| Total assertions | 211,808,360 | 211,720,444 |
| Failed | 0 | 0 |
| ORM Core | 1,371,747 | 1,371,747 |
| SQLite Memory | 1,600,877 | 1,600,877 |
| Insert Failure | 15 | 15 |
| Storage Track Changes | 50 | 50 |
| Unix domain sockets | 69,692 | 69,690 |
| Multi thread process | 628,596 | 628,607 |
| QuickJS / Core script | 40,840 | 40,840 |
| Wall-clock wrapper seconds | 58 | 61 |
| Exit | 0 | 0 |

Archive checksum and both console summaries verified; 21 per-group totals independently summed per variant and match the overall counts. Aggregate 423,528,804 assertions, zero failures. Assertion counts vary for some concurrent/time-dependent tests; this is not a performance benchmark or a proof of exhaustive coverage. Gate exit 0.

Profile: Linux x86-64, Ryzen 9 6900HX, FPC 3.2.5, O3, native mORMot x64mm server, OpenSSL 4.1.1, dynamic SQLite 3.54.1 alt1. Options --nontp --fullthreads. Headless suite; no UI coverage, no external database credentials, Oracle explicitly skipped, DuckDB server no assertions. Do not equate available-suite PASS with universal backend coverage or proof of leak freedom. Extended Labs, Debian and lifecycle/reentrancy review remain open.

## Provenance

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C3 (local): `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- Archive SHA-256: `496231bf8f6ce42bedebd57337d49d0439070c74e8a0ec21d52206efd8cea8f5`
- Official executable: `d8929dc6d6e12a06ece9ae9951ae0b0a2eb925a3ded8eb67080206450791531e`
- C3 executable: `f143d6079e067eb3dcbebe34a9fa2606650bb30ddc08f042a20cbc1176694ac2`
- SQLite library: `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`

Raw logs private. Freeze C3. Forum and paper should describe the proposals as experimental and acknowledge familiarity with mORMot2 internals is still developing, without self-deprecating claims about general developer competence. Refactoring into smaller private methods remains deferred until after forum publication.
