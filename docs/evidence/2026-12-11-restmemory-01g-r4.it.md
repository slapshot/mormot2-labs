# RESTMEMORY-01G-R4 — Qualificazione runtime della Patch A

[Provenienza, checksum, diff e risultati dettagliati](2026-12-11-restmemory-01g-r4.md).

Entrambi gli archivi verificati. Primo tentativo interrotto dal controllo CRLF (exit 2, nessuna compilazione). Secondo gate exit 0, upstream d3eb95d0 e candidato locale ad3397bd, FPC 3.2.5 e SQLite dinamica 3.54.1 alt1.

| Prova | Originale | Patch A |
|---|---:|---:|
| Controllo ordinario | 11/11 | 11/11 |
| Add diretto | 12/14 | 14/14 |
| Batch diretto | 12/14 | 14/14 |
| Ultima cancellazione | 3/6 | 3/6 |
| Flush fallito e retry | 1/4 | 1/4 |

98 asserzioni eseguite, 10/10 esiti conformi alla matrice, zero leak in tutte le esecuzioni. Il rifiuto con ID esplicito e ID duplicato ora restituisce zero. Batch default status 200 con risultato zero; batch strict status 666 senza risultati. I controlli positivi funzionano. La correzione locale di MainEngineAdd è qualificata per gli scenari riprodotti; non per l'intero framework. Ultima cancellazione e retry restano distinti e aperti. Nessuna modifica o pubblicazione upstream; necessaria regressione estesa.
