# mORMot2 Labs

Practical Object Pascal and mORMot2 experiments: OOP, algorithms, data structures, concurrency, persistence, native web applications and reproducible performance benchmarks.

[Italiano](README.it.md)

## Status

The historical laboratories are being imported as a clean, reviewed snapshot, not as the history of another repository. Existing lab numbers are preserved. New labs start at 41. Historical results are not a claim that the standalone repository has passed its own regression suite.

## Development environment

- Linux x86_64 (Arch/Omarchy and Debian 13)
- Free Pascal 3.2.5
- mORMot2 2.4.18232, pinned revision `ead6470c0c4abba78c11ca8bc157e5cfee804972`
- Python 3 standard library for local test and benchmark drivers

Tests run locally; no GitHub Actions are required. Debug builds use HeapTrc, release benchmarks run separately. No production services or credentials are required by the laboratories.

English is the primary language for documentation; Italian is maintained in the same repository. Imported legacy documentation may remain Italian until translated.

## Licensing

Only original laboratory material approved for publication will be imported. External libraries retain their own licenses and are referenced rather than redistributed. A project-wide license must be explicitly selected before granting third-party reuse rights.

## Safety

Experimental code, not production-ready software. Use synthetic data, loopback listeners and temporary databases. Do not publish private infrastructure details, credentials, raw diagnostic logs or unrelated product source code.

## Laboratory index

[Browse the imported laboratories](labs/README.md) · [Roadmap](docs/ROADMAP.md).

Current snapshot: Labs 01–08, 30, 30B, 30C, 31, 41–43. The remaining historical labs and supporting material are pending review. Local build and benchmark commands are listed in the index. No standalone validation has been claimed.
