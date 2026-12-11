# Lab 53E / RESTMEMORY-01E — Native dirty tracking and SQLite flush

[Italiano](README.it.md) · [Campaign](../../docs/RESTMEMORY.md)

**Candidate — NOT RUN.** Normal add/update/delete with nonempty source, plus opt-in strict issue #3 reproduction. No automatic retry or durability guarantee.

Ownership: server owns its model and storage (or the explicit fixture owns the model); callers own returned copies. Resident pointers must not escape the storage lock. Use isolated synthetic fixtures only.

```bash
bash scripts/test-native.sh 53e-restmemory-tracking
```

Strict issue probe (after debug build, in a fresh directory; nonzero is a real failed invariant, not a PASS):

```bash
root="$PWD"
run="$(mktemp -d "$root/build/labs/53e-restmemory-tracking/runs/issue3-XXXXXXXX")"
(cd "$run"; HEAPTRC="log=$run/heaptrc.log" timeout 180 "$root/build/labs/53e-restmemory-tracking/53e-restmemory-tracking" issue3) 2>&1 | tee "$run/test.log"
```
Use Bash with `set -o pipefail` to preserve the failure exit status. See [issue #3](https://github.com/slapshot/mormot2-labs/issues/3).

A second strict reproduction uses `issue3-failure` instead of `issue3`: SQLite BEFORE INSERT trigger with RAISE(ABORT), remove trigger, retry without new source mutations. The normal suite additionally exercises direct resident mutation under lock and TrackChangeUpdated. Neither probe covers uncertain commit or crash.

## Evidence 2026-12-11

[RESTMEMORY-01G-R1](../../docs/evidence/2026-12-11-restmemory-01g-r1.md): both anomalies reproduced at pin. New opt-in `batch-diagnostic` compares default and boRollbackOnError, candidate NOT RUN.

## R2 / R3 — Explicit-ID insertion

[RESTMEMORY-01G-R2](../../docs/evidence/2026-12-11-restmemory-01g-r2.md): single-operation batch reports a positive ID despite SQL rejection, even with boRollbackOnError. Opt-in `add-diagnostic` isolates direct Add and duplicate ID; NOT RUN.
