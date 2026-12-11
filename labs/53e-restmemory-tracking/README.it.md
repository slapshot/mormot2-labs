# Lab 53E / RESTMEMORY-01E — Dirty tracking nativo e flush SQLite

[English](README.md) · [Campagna](../../docs/RESTMEMORY.it.md)

**Candidato — NON ESEGUITO.** Add/update/delete con sorgente non vuota, più riproduzione rigorosa opzionale dell'issue #3. Nessuna garanzia di retry automatico o durabilità.

Ownership: il server possiede modello e storage (oppure il modello è della fixture esplicita); il chiamante possiede le copie. I riferimenti residenti non escono dal lock. Solo fixture sintetiche isolate.

```bash
bash scripts/test-native.sh 53e-restmemory-tracking
```
Per la riproduzione rigorosa opzionale dell'issue #3, vedere i comandi nella [versione inglese](README.md). Il codice di uscita non zero deve restare un fallimento reale.


Il secondo riproduttore opzionale usa `issue3-failure` al posto di `issue3`: trigger SQLite BEFORE INSERT con RAISE(ABORT), rimozione trigger e retry senza altre mutazioni. Il test normale include TrackChangeUpdated su oggetto residente sotto lock. Non simula esito incerto o crash.

## Evidenze 11 dicembre 2026

[RESTMEMORY-01G-R1](../../docs/evidence/2026-12-11-restmemory-01g-r1.it.md): entrambe le anomalie riprodotte al pin. Il nuovo probe opzionale `batch-diagnostic` confronta default e boRollbackOnError, candidato NON ESEGUITO.

## R2 / R3 — Inserimento con ID esplicito

[RESTMEMORY-01G-R2](../../docs/evidence/2026-12-11-restmemory-01g-r2.it.md): il batch a singola operazione restituisce ID positivo nonostante il rifiuto SQL, anche con boRollbackOnError. Probe opzionale `add-diagnostic` per isolare Add diretto e ID duplicato; NON ESEGUITO.
