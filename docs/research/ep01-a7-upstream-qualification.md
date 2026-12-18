# EP01-A7 — Official upstream TExternalProcess callback-failure qualification

Date: 18 December 2026. **Status: PREPARED / NOT EXECUTED**.

## Upstream resolution

Arnaud Bouchez merged [synopse/mORMot2@9f0c138b68c6442b9071a0a0fb7922990f5e6aa7](https://github.com/synopse/mORMot2/commit/9f0c138b68c6442b9071a0a0fb7922990f5e6aa7), mORMot2 2.4.18840. Threaded callback exceptions now suppress only the failed stream callback; both pipes continue draining; `CallbackFailures: TExternalProcessCallbackFailures` indicates `epcfOutput`, `epcfError`, or both. `WaitFor` and `ExitCode` continue reporting the child status. Synchronous `RunRedirect` still propagates exceptions.

The experimental EP01 patch `cd41c08c4739c78323f93633b87a573a036bd2fc` implemented the same draining/suppression goals but chose an `EExternalProcessCallback` exception from `WaitFor`. That API policy was not adopted. This independent qualification follows the upstream contract, not the experimental exception contract.

## Immutable research baselines

- Official old baseline `bf51968f4862d197727495dcf264783830fbb0d8`.
- Experimental patch `cd41c08c4739c78323f93633b87a573a036bd2fc` on slapshot/mORMot2.
- Original frozen EP01-A6D final review `docs/research/ep01-a6d-final-review.md`. A2–A6B: 4,040 executed assertions, 78 HeapTrc gates. A6C: 240 healthy-path samples, no systematic slowdown observed; only within original A/B scope.
- New official candidate: `9f0c138b68c6442b9071a0a0fb7922990f5e6aa7`.
- Never rewrite original A6B/A6C scripts or experimental histories; do not modify product pins.

## Native correctness qualification

A7 adapts independent LAB 54C2–54C5 test oracles:
- 54C2 deterministic callback/ACK/child marker: failure flag plus child success without `WaitFor` exception.
- 54C3 both directions: healthy peer callback still receives complete output.
- 54C4 both directions: after a callback failure the other stream drains a complete 2 MiB binary payload; child marker verifies completion.
- 54C5 initial timeout, completed and repeated `WaitFor`, exit status 7, both callback failure flags, opposite-stream delivery, worker cleanup and independent POSIX reap.

The deterministic fixtures, Linux shell child protocols, callback observer lifetime, original output content assertions, and HeapTrc remain mandatory. The new `scripts/lab54-ep01-a7-qualify.sh` pins the official SHA, checks clean checkouts and FPC 3.2.5/x86_64-linux, collects 33 sequential runs and 33 HeapTrc checks in ignored local evidence. It requires successful builds and run markers; actual assertion totals are reported, not guessed. **No runtime execution has been conducted by the GitHub connector.** Inspect the source and build locally before asserting PASS.

## How to run (from a Linux workstation)

Use separate existing checkouts/worktrees; keep the A6 baseline checkouts unchanged. For example:

```bash
set -euo pipefail
LAB="$HOME/MyProjects/Dev-Projects/labs/mormot2-labs"
UP="$HOME/MyProjects/Dev-Projects/pascal/mORMot2-upstream"
git -C "$LAB" fetch origin feature/lab54-ep01-a7-upstream-qualification
git -C "$LAB" switch feature/lab54-ep01-a7-upstream-qualification
git -C "$UP" fetch origin 9f0c138b68c6442b9071a0a0fb7922990f5e6aa7
git -C "$UP" worktree add --detach "$HOME/mormot2-ep01-a7-upstream" 9f0c138b68c6442b9071a0a0fb7922990f5e6aa7
bash "$LAB/scripts/lab54-ep01-a7-qualify.sh" "$HOME/mormot2-ep01-a7-upstream"
```

The example assumes `$UP` is the appropriate synopse remote and the destination worktree does not exist. Explicitly verify the remote if the local clone differs.

## Remaining gates

1. Compile and run A7 native tests, validate real assertion counts, HeapTrc 0, liveness and child markers. Inspect any failure rather than changing the upstream code.
2. Run the new upstream's own targeted regression tests in the same pinned checkout.
3. Compare healthy-path benchmarks with the frozen baseline (240 samples, alternating paired-order rounds, same toolchain/build flags); existing A6C is pinned to the experimental SHA and cannot be run against A7 unchanged. Write a separate A7 benchmark runner rather than editing A6C.
4. If all pass, summarize both correctness and benchmark findings to Arnaud on the existing Synopse forum thread. Linux/FPC testing does not certify Windows/Delphi.

No upstream PR, production update or merge into `dev`/`main` is authorized by this preparation alone.
