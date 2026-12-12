# RESTMEMORY-01G-R5 — Evidenza A/B mirata Patch B

[Provenienza, checksum e dati completi](./2026-12-12-restmemory-01g-r5.md).

Archivio verificato. Upstream d3eb95d0, candidato indipendente dd9a131a, FPC 3.2.5, SQLite 3.54.1 alt1 (stesso hash R4). Due build integrali parallele 10 s; runtime e controlli 1 s. Zero blocchi non liberati nei 12 report.

| Prova | Originale | Patch B |
|---|---:|---:|
| Tracking ordinario | 11/11 | 11/11 |
| Ultima cancellazione | 3/6 | 6/6 |
| Ciclo storage vuoto | 13/17 | 17/17 |
| Add diretto | 12/14 | 12/14 |
| Batch singolo | 12/14 | 12/14 |
| Flush/retry | 1/4 | 1/4 |

132 asserzioni; tutte conformi alla matrice prevista. SQLite conserva uno/tre record con la baseline, zero con la patch. Ripopolamento e flush ripetuti corretti. Patch A assente, difetti Add/Batch e retry invariati.

**Gate exit 1, non ancora PASS formale.** Nei due log empty-deletion il secondo source ID viene spezzato dall'output del runner. Il parser segnala UNEXPECTED nonostante esiti nativi attesi. Aggiunto Flush(Output) dopo la stampa della provenienza; necessario rilancio senza allentare i controlli. Fallback del logger non qualificato da questi test positivi. Regressione estesa ancora da eseguire; nessun invio upstream.
