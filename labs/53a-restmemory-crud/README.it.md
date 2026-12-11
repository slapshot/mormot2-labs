# Lab 53A / RESTMEMORY-01A — CRUD FullMemory e ownership delle copie

[English](README.md) · [Campagna](../../docs/RESTMEMORY.it.md)

**Candidato — NON ESEGUITO.** Inserimento, lettura, modifica esplicita, cancellazione e store indipendenti. Nessuna garanzia di durabilità.

Ownership: il server possiede modello e storage (oppure il modello è della fixture esplicita); il chiamante possiede le copie. I riferimenti residenti non escono dal lock. Solo fixture sintetiche isolate.

```bash
bash scripts/test-native.sh 53a-restmemory-crud
```
