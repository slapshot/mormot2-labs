# Lab 53D / RESTMEMORY-01D — JSON and SynLZ snapshots

[Italiano](README.it.md) · [Campaign](../../docs/RESTMEMORY.md)

**Candidate — NOT RUN.** Exact roundtrip, UTF-8, Int64, invalid binary rejection and file reopen. Not an atomic snapshot or power-loss test.

Ownership: server owns its model and storage (or the explicit fixture owns the model); callers own returned copies. Resident pointers must not escape the storage lock. Use isolated synthetic fixtures only.

```bash
bash scripts/test-native.sh 53d-restmemory-snapshot
```
