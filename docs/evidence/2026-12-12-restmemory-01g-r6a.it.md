# RESTMEMORY-01G-R6A — contratto di retry (candidato, NON ESEGUITO)

[Versione inglese e riferimenti](2026-12-12-restmemory-01g-r6a.md).

Heartbeat resta sul pin ufficiale attuale. Conserviamo baseline e candidati A/B indipendenti; rivalidiamo eventuali correzioni upstream. Fork temporaneo solo se necessario al prodotto e dopo qualificazione combinata. Nessun aggiornamento automatico.

Il sorgente azzera flag dirty e cancellazioni prima dell'esito. BatchSend senza Results non prova il successo per riga; un errore può significare mancata applicazione oppure risposta persa dopo applicazione. Vietato dedurre che ogni errore renda sicuro il replay.

R6A usa Patch B esatta e SQLite reale in memoria, subclass nativa R5C; Patch A assente. Una build, tre probe:

| Prova | Atteso |
|---|---:|
| Tracking ordinario | 11/11 |
| Add/update/delete misti, rifiuto pre-SQL e retry | 7/10 |
| INSERT applicato, risposta persa simulata | 8/8 |

Nel primo scenario i tre fallimenti previsti sono mancato reinvio, nuovo insieme di payload errato, ID cancellato ancora presente. Nel secondo si verifica che la scrittura sia già applicata nonostante False; numero di invii del secondo flush solo diagnostico. 29 asserzioni previste. PASS del gate = comportamento atteso riprodotto, non correzione. Nessun cambio al framework.

Progettazione successiva: separare stato in-flight immutabile e nuove mutazioni; distinguere non applicato, confermato, parziale/incerto; riconciliazione o idempotenza prima del replay incerto; verificare confini transazionali, esiti per riga, riuso ID e concorrenza. Nessuna garanzia di durabilità a crash.

## Risultato runtime verificato — 12 dicembre 2026

SHA256 verificato `41a0cc3d35123e05353f60e4942dddb2234d9e12c792e1b17dff9a5cfcfe694b`. Labs `205c2e279dc52fa2b7ca4ebb92e1e7d73123c034`, Patch B e69013e0; FPC 3.2.5 e SQLite 3.54.1 alt1, stesso hash e source ID atteso. Gate exit 0; build 10 s; runtime 0 s alla risoluzione intera. Ordinario 11/11; misto 7/10 con tre fallimenti attesi; lost reply 8/8. 29 asserzioni, tre heap trace senza blocchi non liberati. Misto: success=1 retry_calls=0 target_rows=2 old_matching=2 new_matching=0; lost reply: retry_success=1 retry_calls=0 target_rows=1. Confermata perdita dello stato pendente dopo rifiuto pre-SQL; inserimento già applicato nel caso di risposta persa. Non è ancora una correzione della Patch C; nessuna simulazione crash/rete.
