# Lab 53A / RESTMEMORY-01A — FullMemory CRUD and detached ownership

[Italiano](README.it.md) · [Campaign](../../docs/RESTMEMORY.md)

**Candidate — NOT RUN.** Add, retrieve, explicit update, delete, independent stores. No durability claim.

Ownership: server owns its model and storage (or the explicit fixture owns the model); callers own returned copies. Resident pointers must not escape the storage lock. Use isolated synthetic fixtures only.

```bash
bash scripts/test-native.sh 53a-restmemory-crud
```
