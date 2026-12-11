# Lab 53B / RESTMEMORY-01B — Identità e ricerca nello storage

[English](README.md) · [Campagna](../../docs/RESTMEMORY.it.md)

**Candidato — NON ESEGUITO.** Ricerca hash ID sotto lock, copie GetOne e SearchCopy, insieme esatto degli ID per un campo. Nessuna garanzia di join o SQL generale.

Ownership: il server possiede modello e storage (oppure il modello è della fixture esplicita); il chiamante possiede le copie. I riferimenti residenti non escono dal lock. Solo fixture sintetiche isolate.

```bash
bash scripts/test-native.sh 53b-restmemory-storage
```
