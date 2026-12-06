# mORMot2 Labs

Practical Object Pascal and mORMot2 experiments: OOP, algorithms, data structures, concurrency, persistence, native web applications and reproducible performance benchmarks.

[Italiano](README.it.md) · [Laboratory index](labs/README.md) · [Roadmap](docs/ROADMAP.md) · [Migration status](docs/MIGRATION.md)

## Status

Candidate standalone snapshot: 60 Pascal programs, 51 registered native suites, 9 external-integration programs and three benchmark-only descriptions. Historical source and assets have been migrated; complete historical external test and benchmark parity remains pending. The first standalone qualification passed at a specific revision; later changes require a new gate.

## Development environment

- Linux x86_64 (Arch/Omarchy and Debian 13)
- Free Pascal 3.2.5
- mORMot2 2.4.18232, pinned revision `ead6470c0c4abba78c11ca8bc157e5cfee804972`
- Python 3 for external oracles and benchmark drivers only

Use `MORMOT_DIR` to point to a compatible upstream checkout with the required static dependencies and `FPC_BIN` to select the compiler if necessary. No GitHub Actions. Local debug builds use HeapTrc, release benchmarks run separately. See migration status for prepared commands and limitations.

English is the primary language for documentation; Italian is maintained in the same repository.

## Publication and licensing

Experimental code, not production-ready software. Use synthetic data, loopback listeners and owned temporary databases. Do not publish private infrastructure details, credentials, raw diagnostic logs or unrelated product source code. External libraries retain their own licenses and are referenced rather than redistributed. A repository-wide license must be explicitly selected before granting third-party reuse rights.

## Evidence and book

[First qualification](docs/evidence/2026-12-06-standalone.md) · [Book project and sample chapter](docs/book/README.md). Historical candidate/NOT RUN labels in individual lab sheets describe import status; revision-specific evidence takes precedence.

[Gate 02: 67 external tests passed](docs/evidence/2026-12-06-gate02.md). The 41 newly added external checks remain candidates.
