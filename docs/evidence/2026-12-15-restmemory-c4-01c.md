# RESTMEMORY-C4-01C — Official headless comparison evidence

**Verdict: PASS** · 15 December 2026 · Omarchy Linux x86-64

## Scope and pinned revisions

The official mORMot2 regression suite was rebuilt and executed sequentially against three detached revisions:

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`

Toolchain and runtime: FPC 3.2.5 (pinned `ppcx64`), x86-64 O3, mORMot x64MM, dynamic SQLite 3.54.1, OpenSSL 4.1.1. The preflight verified the compiler, SQLite library and all three static support objects. All three executables had complete `ldd` resolution.

## Results

| Revision | Groups | Assertions | Failed | Exit | Runtime |
|---|---:|---:|---:|---:|---:|
| Official | 21 | 211,886,358 | 0 | 0 | 54.49 s |
| C3 | 21 | 211,712,414 | 0 | 0 | 53.15 s |
| C4 | 21 | 211,634,604 | 0 | 0 | 54.75 s |

All three runs reported the same 21 group names, zero failures in every group, reconciled group/overall totals, the official success terminator and exit code zero. Total assertions across the three independent runs: 635,233,376.

The official SQLite ORM test source includes `TTestSqliteMemory.StorageTrackChanges` (`test/test.orm.sqlite3.pas`, declaration at line 159 and implementation at line 3106). The full official suite was executed with `--nontp --fullthreads`.

## Build and diagnostics

| Revision | Lines compiled | Compiler elapsed | Diagnostics |
|---|---:|---:|---|
| Official | 774,126 | 22.0 s | 1 warning |
| C3 | 774,313 | 21.3 s | 1 warning |
| C4 | 774,357 | 21.1 s | 1 warning |

The single warning in each build is identical and outside the candidate change: `mormot.core.threads.pas(738,15) Warning: (3057) An inherited method is hidden by "TerminatedSet;"`. No fatal compiler errors or unresolved runtime libraries were found.

## Source and lifecycle review

The official-to-C4 framework diff is limited to `src/orm/mormot.orm.storage.pas`. C4-01 extracts capture, send/result validation and completion into three private methods. Review confirms that traversal order, capture lock interval, dirty/deletion clearing order, writable wire-copy ownership, unlocked send, expected-result validation, replay admission and nested-finally cleanup are preserved. No algorithmic optimization was introduced. Concurrent destruction of the storage object remains unsupported and out of scope.

The assertion totals are not a performance metric and need not be identical across time/concurrency-sensitive test runs. This gate establishes full available headless-suite correctness for the three pinned revisions; it does not establish a speedup or statistical equivalence.

## Evidence integrity

- Full comparison archive SHA-256: `2b670a288a1255c19897208830645f7f4b059a65af83e0fc383435006841bc06`
- Separate dependency-preflight archive SHA-256: `5b8f0800796e53a7bfb4bcaca827d75bfce7533877103385e7f11cbf5ad9a5fb`
- Binary SHA-256 official: `d00726eb382f202f0dfede434bfe38375a9d4e2396888aad793cfbce3928bd1f`
- Binary SHA-256 C3: `13a73b6e7b4e6eece03e514e39d66e12873932b04adc7acd8feb1b3b1983eb84`
- Binary SHA-256 C4: `56bfd13a63c90f38676ecdb0eb1651ac5561e1b5daa811acc24c594ac2c893d1`

Raw logs and host metadata remain in the local evidence archive, not in the repository. No merge, upstream push or product integration was performed.
