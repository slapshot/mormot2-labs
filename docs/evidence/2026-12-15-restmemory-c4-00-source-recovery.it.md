# RESTMEMORY-UPSTREAM-01C-C4-00 — Recupero delle sorgenti

Data: 15 dicembre 2026 (Europe/Rome)

**Stato: PARZIALE / BLOCCATO — sorgente ufficiale recuperato; sorgente C3 esatto non disponibile.**

## Ambito e integrità del branch

- Repository Labs: `slapshot/mormot2-labs`.
- Branch: `feature/lab-restmemory-c4`.
- Head corrente verificato: `5b567b035e19f7d21fde1ad4eab279a123b5db58`.
- Confronto con la revisione iniziale dichiarata `3d8096ea40324e5db1ae89ef266d1e51782d264a`: 4 commit avanti, 0 indietro. Le modifiche confrontate riguardano soltanto `PROGRESS.md`, `PROGRESS.it.md` e i due documenti del piano C4. Nessuna sorgente del framework è stata modificata.
- Prima del gate sono stati letti `AGENTS.md`, entrambi i progress file e i due piani C4.

## Sorgente ufficiale mORMot2 — recuperata

GitHub risolve il commit ufficiale esatto:

- Repository: `synopse/mORMot2`.
- Commit: `80bfb37efa3dadca3d91ba789af220b55e46dc87`.
- Messaggio: `orm: several fixes to the ORM process - as reported by Antonio on the forum`.
- Parent: `6289463a555345c5dd835e5d193e546c6c55d656`.
- Versione framework nel commit: `2.4.18740`.
- Unità storage: `src/orm/mormot.orm.storage.pas`.
- Git blob SHA-1 a questa revisione: `e68fd81994b651cfa17a28d19fb7f5ee907b70f2`. È l'identificatore Git del blob, non il checksum SHA-256 del file.

Il commit esatto e la relativa sorgente storage sono accessibili:
https://github.com/synopse/mORMot2/commit/80bfb37efa3dadca3d91ba789af220b55e46dc87

Il diff del commit conferma le correzioni upstream A/B/D e i relativi test di regressione. Questo stabilisce la sorgente ufficiale di confronto per C4, ma non recupera C3.

## Candidato C3 — non recuperato

Candidato locale atteso:

`e2b75fd6530e1cbe865f0d740ac51875595d7bd0`

SHA-256 atteso di `mormot.orm.storage.pas`:

`c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`

Verifiche di recupero effettuate:

1. Ricerca commit GitHub in `slapshot/mormot2-labs`: commit non trovato.
2. Ricerca commit GitHub in `synopse/mORMot2`: commit non trovato.
3. Ricerca GitHub del C3 SHA completo: nessun risultato.
4. Ricerca pubblica del SHA-256 atteso del file: nessun risultato.
5. Il precedente inventario della workstation (15 dicembre 2026, 08:43 UTC) segnalava i commit C3 e ufficiale assenti da tutti i worktree mORMot2 esaminati e nessun archivio/evidenza RESTMEMORY nelle directory controllate.

L'evidenza pubblica C3-R1 registra il candidato, lo SHA-256 atteso dell'unità storage e lo SHA-256 dell'archivio di evidenza C3-R1:

- SHA-256 archivio C3-R1: `dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938`.
- SHA-256 unità storage C3: `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`.

Questi riferimenti identificano gli artefatti attesi, ma non contengono i byte esatti della sorgente C3 né il diff candidato. Gli estratti del paper e i riepiloghi dei benchmark non sostituiscono il sorgente.

## Decisione sul gate

**C4-00 non è completato.** La sorgente ufficiale è stata recuperata e il parent verificato, ma la sorgente C3 esatta non è disponibile. Non è quindi possibile controllare lo SHA-256 richiesto.

- C3 resta congelato e invariato.
- Nessuna modifica al sorgente framework per C4.
- Nessuna build, test nativo, oracle SQL o benchmark C4 eseguito.
- Refactoring strutturale C4-01 ed esperimenti algoritmici C4-02 NON AVVIATI.
- Nessun sorgente C3 è stato ricostruito da estratti o dedotto dai risultati benchmark.

## Condizione necessaria per riprendere

Recuperare l'oggetto commit C3 originale, il file esatto `mormot.orm.storage.pas` oppure un archivio/patch che contenga la sorgente candidata originale. Verificare lo SHA-256 del file rispetto al valore atteso sopra prima di creare qualsiasi worktree sorgente C4 o modificare il codice framework. Se la verifica fallisce, mantenere il gate bloccato.
