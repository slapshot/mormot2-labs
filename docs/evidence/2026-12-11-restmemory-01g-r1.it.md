# RESTMEMORY-01G-R1 — Evidenze (11 dicembre 2026)

[Provenienza, checksum, revisioni e riferimenti sorgente](2026-12-11-restmemory-01g-r1.md).

Archivio verificato SHA256. FPC 3.2.5, mORMot2 18b2c462, SQLite dinamica 3.54.1 alt1.

| Prova | Asserzioni | Fallite | Exit | Leak |
|---|---:|---:|---:|---:|
| Ultima cancellazione | 6 | 3 | 1 | 0 |
| Inserimento rifiutato e retry | 4 | 3 | 1 | 0 |

Il controllo ordinario 11/11 è riportato dall'operatore, non incluso nell'archivio. L'ultima cancellazione lascia una riga residua nonostante due flush positivi. Il trigger SQL rifiuta l'inserimento, ma flush e retry restituiscono true e SQLite resta vuoto.

Il contratto BatchSend distingue HTTP 200 dal successo delle operazioni individuali. TrackChangesAndFlush usa le opzioni predefinite, ignora i risultati individuali e azzera lo stato pendente prima dell'esito. Il riproduttore opzionale batch-diagnostic confronta batch default e boRollbackOnError con controllo positivo dopo rimozione del trigger. Candidato, NON ESEGUITO; non qualifica rollback multi-riga o esito incerto.

[Issue #3](https://github.com/slapshot/mormot2-labs/issues/3) aperta. Nessuna modifica upstream o del prodotto.
