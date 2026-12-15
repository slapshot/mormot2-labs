# RESTMEMORY-UPSTREAM-01C-C4-00 — Source recovery

Date: 15 December 2026 (Europe/Rome)

**Status: PARTIAL / BLOCKED — official source recovered; exact C3 source unavailable.**

## Scope and branch integrity

- Labs repository: `slapshot/mormot2-labs`.
- Branch: `feature/lab-restmemory-c4`.
- Current branch head checked: `5b567b035e19f7d21fde1ad4eab279a123b5db58`.
- Comparison against the declared starting point `3d8096ea40324e5db1ae89ef266d1e51782d264a`: 4 commits ahead, 0 behind. The compared changes are limited to `PROGRESS.md`, `PROGRESS.it.md` and the two C4 plan documents. No framework source was changed.
- `AGENTS.md`, both progress files and both C4 plan documents were read before this gate.

## Official mORMot2 source — recovered

GitHub resolves the exact official commit:

- Repository: `synopse/mORMot2`.
- Commit: `80bfb37efa3dadca3d91ba789af220b55e46dc87`.
- Message: `orm: several fixes to the ORM process - as reported by Antonio on the forum`.
- Parent: `6289463a555345c5dd835e5d193e546c6c55d656`.
- Framework version in the commit: `2.4.18740`.
- Storage unit: `src/orm/mormot.orm.storage.pas`.
- Git blob SHA-1 at this revision: `e68fd81994b651cfa17a28d19fb7f5ee907b70f2`. This is Git's blob identifier, not a SHA-256 file checksum.

The exact commit and its storage source are accessible:
https://github.com/synopse/mORMot2/commit/80bfb37efa3dadca3d91ba789af220b55e46dc87

The commit diff confirms the upstream A/B/D fixes and their regression tests. This establishes the official comparison source for C4; it does not recover C3.

## C3 candidate — not recovered

Expected local candidate:

`e2b75fd6530e1cbe865f0d740ac51875595d7bd0`

Expected SHA-256 for `mormot.orm.storage.pas`:

`c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`

Recovery checks performed:

1. GitHub commit lookup in `slapshot/mormot2-labs`: no commit found.
2. GitHub commit lookup in `synopse/mORMot2`: no commit found.
3. GitHub commit search for the full C3 SHA: no results.
4. Public code search for the expected file SHA-256: no results.
5. The prior workstation inventory (15 Dec 2026, 08:43 UTC) reported the C3 and official commit objects missing from all examined mORMot2 worktrees and no RESTMEMORY archive/evidence in the locations it scanned.

The public C3-R1 evidence records the candidate SHA, expected storage-unit SHA-256 and C3-R1 evidence archive SHA-256:

- C3-R1 archive SHA-256: `dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938`.
- C3 storage unit SHA-256: `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`.

Those records identify the expected artifacts but do not contain the exact C3 source bytes or candidate diff. Paper excerpts and benchmark summaries are not substitutes for the source.

## Gate decision

**C4-00 is not complete.** The official source is recovered and its parent verified, but the exact C3 source is not available. The required C3 SHA-256 cannot be checked.

- C3 remains frozen and unchanged.
- No C4 framework source changes were made.
- No C4 build, native test, SQL oracle or benchmark was run.
- C4-01 structural refactoring and C4-02 algorithm experiments are NOT STARTED.
- No C3 source was reconstructed from excerpts or inferred from benchmark results.

## Required condition to resume

Recover the original C3 commit object, exact `mormot.orm.storage.pas` file, or an archive/patch containing the original candidate source. Verify the file SHA-256 against the expected value above before creating any C4 source worktree or editing framework code. If that verification fails, keep the gate blocked.
