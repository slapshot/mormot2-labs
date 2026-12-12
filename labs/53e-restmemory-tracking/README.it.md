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

## R5 — Candidato Patch B indipendente (NON ESEGUITO)

`bash scripts/qualify-restmemory-patch-b.sh` crea worktree separati per framework e Labs con la baseline R4 d3eb95d0 e un candidato locale che modifica soltanto mormot.orm.storage.pas. Patch A volutamente assente. Il ritorno anticipato richiede sia memoria vuota sia assenza di cancellazioni pendenti; la scansione vuota non indicizza un array vuoto; in caso di errore BatchSend il logger di classe è fallback se l'interfaccia è nil (difesa non qualificata dai probe di cancellazione riuscita). Invariati retention dello stato dirty, risultati per riga e retry. Due build integrali indipendenti in parallelo; prove native sequenziali. Hash SQLite identico a R4 e source ID verificato in ogni probe. Nuovo probe `empty-deletion`: memoria inizialmente vuota, cancellazione singola e multipla, flush ripetuto e ripopolamento (17 asserzioni previste). Matrice attesa originale -> Patch B: ordinario 11/11 invariato; issue3 3/6 -> 6/6; empty-deletion 13/17 -> 17/17; Add e Batch diretti 12/14 invariati; retry 1/4 invariato. Previsioni da qualificare a runtime. Nessun invio upstream.
