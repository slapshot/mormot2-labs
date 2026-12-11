# Lab 53B / RESTMEMORY-01B — Storage identity and search

[Italiano](README.it.md) · [Campaign](../../docs/RESTMEMORY.md)

**Candidate — NOT RUN.** Hashed ID lookup under lock, detached GetOne and SearchCopy, exact single-field matching ID sets. No joins or general SQL claim.

Ownership: server owns its model and storage (or the explicit fixture owns the model); callers own returned copies. Resident pointers must not escape the storage lock. Use isolated synthetic fixtures only.

```bash
bash scripts/test-native.sh 53b-restmemory-storage
```
