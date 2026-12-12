# RESTMEMORY-01G-R6B — confini transazionali (NON ESEGUITO)

[Versione inglese e riferimenti](2026-12-12-restmemory-01g-r6b.md).

AutomaticCommit conferma ogni blocco; OnError può annullare soltanto la transazione ancora attiva. Prova nativa su SQLite reale in memoria: DELETE riuscita seguita da UPDATE rifiutata con trigger BEFORE UPDATE RAISE(ABORT). Encoding JSON PUT esplicito (boNoModelEncoding), non ancora il percorso ottimizzato del tracking.

| Configurazione | Stato atteso | Record cancellato | Record aggiornato |
|---|---|---|---|
| Default, 10000 righe | 200, errore per riga | assente | originale |
| Strict, 10000 righe | non-200 | presente | originale |
| Strict, 1 riga | non-200 | assente | originale |

21 asserzioni più 11 ordinarie; una build. Verifica stato SQL esatto, risultati, transazione chiusa e controllo positivo. Predizioni da qualificare. Nessuna modifica framework, garanzia di retry o accesso al prodotto.
