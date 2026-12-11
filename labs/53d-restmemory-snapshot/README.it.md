# Lab 53D / RESTMEMORY-01D — Snapshot JSON e SynLZ

[English](README.md) · [Campagna](../../docs/RESTMEMORY.it.md)

**Candidato — NON ESEGUITO.** Roundtrip esatto, UTF-8, Int64, rifiuto binario invalido e riapertura file. Non qualifica snapshot atomici o power loss.

Ownership: il server possiede modello e storage (oppure il modello è della fixture esplicita); il chiamante possiede le copie. I riferimenti residenti non escono dal lock. Solo fixture sintetiche isolate.

```bash
bash scripts/test-native.sh 53d-restmemory-snapshot
```
