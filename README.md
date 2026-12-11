# mORMot2 Labs

Practical Object Pascal and mORMot2 experiments: OOP, algorithms, data structures, concurrency, persistence, native web applications and reproducible performance benchmarks.

[Italiano](README.it.md) · [Laboratory index](labs/README.md) · [Roadmap](docs/ROADMAP.md) · [Migration status](docs/MIGRATION.md)

## Status

Standalone repository: 61 Pascal programs, 52 registered native suites, and migrated external oracles. On 9 December 2026 the full automated gate passed on Arch/Omarchy with 109 external tests; historical harness and benchmark parity remains pending. See the revision-specific evidence below.

## Development environment

- Linux x86_64 (Arch/Omarchy and Debian 13)
- Free Pascal 3.2.5
- Official mORMot2 checkout (no mandatory fixed revision); dynamic SQLite by default
- Python 3 for external oracles, build/benchmark orchestration and reporting

Use `MORMOT_DIR` to point to a clean official checkout with the required non-SQLite static dependencies and `FPC_BIN` to select the compiler. `LAB_MORMOT_SHA` optionally enforces a recorded revision. `LAB_SQLITE_MODE=dynamic` is the default; `static` is available for historical reproduction with compatible objects. No GitHub Actions. Local debug builds use HeapTrc, release benchmarks run separately. See migration status for prepared commands and limitations.

English is the primary language for documentation; Italian is maintained in the same repository.

## Publication and licensing

Experimental code, not production-ready software. Use synthetic data, loopback listeners and owned temporary databases. Do not publish private infrastructure details, credentials, raw diagnostic logs or unrelated product source code. External libraries retain their own licenses and are referenced rather than redistributed. A repository-wide license must be explicitly selected before granting third-party reuse rights.

## Evidence and book

[First qualification](docs/evidence/2026-12-06-standalone.md) · [Book project and sample chapter](docs/book/README.md). Historical candidate/NOT RUN labels in individual lab sheets describe import status; revision-specific evidence takes precedence.

[Gate 02: 67 external tests passed](docs/evidence/2026-12-06-gate02.md). Historical result; superseded in scope by the 9 December gate.

## Parallel builds

From the repository root, after exporting MORMOT_DIR and FPC_BIN:

```bash
python3 scripts/benchmark-build.py --jobs 4 --color always
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

[Current upstream qualification and timing evidence](docs/evidence/2026-12-09-upstream.md): 61 programs, 417.55 s sequential versus 65.27 s at 12 jobs (6.40x). Four jobs are the conservative everyday choice on the measured host. The runner performs clean rebuilds, not incremental builds; do not overlap other builds/tests. See evidence for thermal observations, limitations and the comparison command. [Book case study](docs/book/en/06-01-parallel-builds.md).

## RESTMEMORY campaign (Lab 53)

[Audit and plan](docs/RESTMEMORY.md): four candidate programs/native suites, NOT RUN; historical qualification counts above remain revision-specific.
