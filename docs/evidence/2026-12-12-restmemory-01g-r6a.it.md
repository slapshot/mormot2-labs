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
