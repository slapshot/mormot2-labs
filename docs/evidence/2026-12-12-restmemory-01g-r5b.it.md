# RESTMEMORY-01G-R5B — regressione estesa Patch B verificata

[Provenienza, SHA256 e dati completi](2026-12-12-restmemory-01g-r5b.md).

Gate exit 0, 30/30 suite, 998/998 asserzioni (499 per variante), zero blocchi non liberati nei 30 heap trace. Conteggi per suite identici. Otto worker: 25 s + 25 s di build; runtime e controlli 1 s + 0 s (risoluzione intera). Nessuna regressione rilevata nelle suite selezionate, non è la suite ufficiale completa.

R5C candidato NON ESEGUITO: sottoclasse nativa TRestOrmServerDB con override EngineBatchSend che restituisce 503 prima di SQL, logging disattivato, database SQLite reale già popolato. Attesi originale 3/6 e Patch B 6/6, ordinario 11/11 per entrambi. Verifica assenza di eccezione e restituzione False, non retention/retry. Riutilizza i worktree framework qualificati, nuovi checkout Labs isolati per i test. Nessun invio upstream.
