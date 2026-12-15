# RESTMEMORY-C4-01C — Evidenza confronto headless ufficiale

**Verdetto: PASS** · 15 dicembre 2026 · Omarchy Linux x86-64

## Ambito e revisioni fissate

La suite ufficiale di regressione mORMot2 è stata ricompilata ed eseguita sequenzialmente su tre revisioni detached:

- Official: `80bfb37efa3dadca3d91ba789af220b55e46dc87`
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`

Toolchain e runtime: FPC 3.2.5 (`ppcx64` fissato), x86-64 O3, mORMot x64MM, SQLite dinamica 3.54.1, OpenSSL 4.1.1. Il preflight ha verificato compilatore, libreria SQLite e tre oggetti statici di supporto. Tutti e tre gli eseguibili hanno superato la risoluzione completa delle dipendenze `ldd`.

## Risultati

| Revisione | Gruppi | Asserzioni | Fallite | Exit | Durata |
|---|---:|---:|---:|---:|---:|
| Official | 21 | 211.886.358 | 0 | 0 | 54,49 s |
| C3 | 21 | 211.712.414 | 0 | 0 | 53,15 s |
| C4 | 21 | 211.634.604 | 0 | 0 | 54,75 s |

Tutte e tre le esecuzioni hanno riportato gli stessi 21 nomi di gruppo, zero fallimenti in ogni gruppo, quadratura dei totali di gruppo e complessivi, terminatore ufficiale di successo ed exit code zero. Totale delle asserzioni nelle tre esecuzioni indipendenti: 635.233.376.

Il sorgente dei test ORM SQLite ufficiali include `TTestSqliteMemory.StorageTrackChanges` (`test/test.orm.sqlite3.pas`, dichiarazione alla riga 159 e implementazione alla riga 3106). È stata eseguita la suite ufficiale completa con `--nontp --fullthreads`.

## Build e diagnostica

| Revisione | Righe compilate | Tempo compilatore | Diagnostica |
|---|---:|---:|---|
| Official | 774.126 | 22,0 s | 1 warning |
| C3 | 774.313 | 21,3 s | 1 warning |
| C4 | 774.357 | 21,1 s | 1 warning |

L'unico warning di ciascuna build è identico e non riguarda la modifica candidata: `mormot.core.threads.pas(738,15) Warning: (3057) An inherited method is hidden by "TerminatedSet;"`. Nessun errore fatale di compilazione e nessuna libreria runtime irrisolta.

## Review sorgente e lifecycle

Il diff framework official→C4 è limitato a `src/orm/mormot.orm.storage.pas`. C4-01 estrae capture, invio/validazione risultati e completamento in tre metodi privati. La review conferma la conservazione di ordine di attraversamento, intervallo del lock di capture, ordine di pubblicazione/azzeramento dirty e cancellazioni, ownership della copia wire modificabile, invio senza lock, validazione dei risultati attesi, ammissione replay e cleanup con finally annidati. Non è stata introdotta alcuna ottimizzazione algoritmica. La distruzione concorrente dello storage resta non supportata e fuori ambito.

I totali delle asserzioni non sono una metrica prestazionale e non devono necessariamente coincidere fra esecuzioni sensibili a tempo/concorrenza. Questo gate dimostra la correttezza dell'intera suite headless disponibile per le tre revisioni fissate; non dimostra uno speedup né equivalenza statistica.

## Integrità delle evidenze

- SHA-256 archivio confronto completo: `2b670a288a1255c19897208830645f7f4b059a65af83e0fc383435006841bc06`
- SHA-256 archivio separato preflight dipendenze: `5b8f0800796e53a7bfb4bcaca827d75bfce7533877103385e7f11cbf5ad9a5fb`
- SHA-256 binario official: `d00726eb382f202f0dfede434bfe38375a9d4e2396888aad793cfbce3928bd1f`
- SHA-256 binario C3: `13a73b6e7b4e6eece03e514e39d66e12873932b04adc7acd8feb1b3b1983eb84`
- SHA-256 binario C4: `56bfd13a63c90f38676ecdb0eb1651ac5561e1b5daa811acc24c594ac2c893d1`

Log grezzi e metadati host restano nell'archivio locale delle evidenze, non nel repository. Non sono stati eseguiti merge, push upstream o integrazione prodotto.
