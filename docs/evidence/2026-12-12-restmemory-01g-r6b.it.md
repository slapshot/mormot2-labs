# RESTMEMORY-01G-R6B — confini transazionali (NON ESEGUITO)

[Versione inglese e riferimenti](2026-12-12-restmemory-01g-r6b.md).

AutomaticCommit conferma ogni blocco; OnError può annullare soltanto la transazione ancora attiva. Prova nativa su SQLite reale in memoria: DELETE riuscita seguita da UPDATE rifiutata con trigger BEFORE UPDATE RAISE(ABORT). Encoding JSON PUT esplicito (boNoModelEncoding), non ancora il percorso ottimizzato del tracking.

| Configurazione | Stato atteso | Record cancellato | Record aggiornato |
|---|---|---|---|
| Default, 10000 righe | 200, errore per riga | assente | originale |
| Strict, 10000 righe | non-200 | presente | originale |
| Strict, 1 riga | non-200 | assente | originale |

21 asserzioni più 11 ordinarie; una build. Verifica stato SQL esatto, risultati, transazione chiusa e controllo positivo. Predizioni da qualificare. Nessuna modifica framework, garanzia di retry o accesso al prodotto.

## Risultato runtime verificato — 12 dicembre 2026

SHA256 verificato `3b9ed97742c17496bf4839ee170e8f3a6a80100854538feaf8347f6d5352c5e1`. Labs `3eba3ff7f61000a5a4f73f48661505da39d60578`, Patch B e69013e0; FPC 3.2.5, SQLite 3.54.1 alt1, stesso hash e source ID atteso. Gate exit 0; build 9,8 s compilatore, 10 s wall; ordinario 11/11, partial batch 21/21, zero blocchi non liberati nei due report.

| Modalità | Status | Risultati | Righe | A originale | B presente |
|---|---:|---|---:|---:|---:|
| Default, 10000 | 200 | 200, 304 | 1 | 1 | 0 |
| Strict, 10000 | 666 | nessuno | 2 | 1 | 1 |
| Strict, 1 | 666 | nessuno | 1 | 1 | 0 |

32/32 asserzioni; confermati tutti gli esiti attesi, chiusura delle transazioni e controlli positivi. Rollback strict limitato al blocco attivo nei casi provati; non è una nuova segnalazione di bug. Percorso JSON PUT esplicito, nessuna modifica al framework.
