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
