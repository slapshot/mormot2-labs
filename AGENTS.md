# Laboratory development rules

English is primary; Italian is maintained in the same repository. No GitHub Actions. Use local FPC 3.2.5 and the pinned mORMot2 revision. Preserve lab numbers; new topics start at 41.

## Test architecture

- Native regressions use TSynTestCase and TSynTests (TSynTestsLogged where logging is needed). Register every native suite in scripts/native-suites.txt; use native assertions for internal behavior, ownership, errors, algorithms and concurrency.
- Python is reserved for external processes, independent protocol/database/format oracles, benchmark orchestration and reporting. Never replace a native assertion with Python. Do not remove historical coverage before demonstrating equivalence.
- Keep debug/HeapTrc tests separate from release benchmarks. A zero-assertion run is not a pass. Run only against synthetic fixtures in owned temporary directories or loopback.
- No PASS claim before actual execution with the pinned toolchain. Distinguish candidate source, static review, build, native regression, external integration and benchmark results.

## Publication

Explicit ownership, documented invariants, independent composition roots. Prefer existing framework primitives before implementing alternatives. Keep private product code, secrets, infrastructure details, raw evidence and unlicensed third-party code out of the public tree. Never import another repository's full history. Generated logs can expose hostnames, user names and paths; keep build/ private. Public synthetic passwords and cryptographic known-answer vectors must be clearly labeled fixture-only. Review every proposed publication and preserve attribution and license obligations. Do not mix experiments with production code.
