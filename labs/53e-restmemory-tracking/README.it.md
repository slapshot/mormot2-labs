# Lab 53E / RESTMEMORY-01E — Dirty tracking nativo e flush SQLite

[English](README.md) · [Campagna](../../docs/RESTMEMORY.it.md)

**Candidato — NON ESEGUITO.** Add/update/delete con sorgente non vuota, più riproduzione rigorosa opzionale dell'issue #3. Nessuna garanzia di retry automatico o durabilità.

Ownership: il server possiede modello e storage (oppure il modello è della fixture esplicita); il chiamante possiede le copie. I riferimenti residenti non escono dal lock. Solo fixture sintetiche isolate.

```bash
bash scripts/test-native.sh 53e-restmemory-tracking
```
Per la riproduzione rigorosa opzionale dell'issue #3, vedere i comandi nella [versione inglese](README.md). Il codice di uscita non zero deve restare un fallimento reale.

