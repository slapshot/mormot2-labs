# SCALE-02A — Replica ORM nativa: sorgente e gate candidato

Stato: PASS FUNZIONALE LOCALE (2026-12-14). Pin: `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`. Nessuna modifica alle dipendenze. [Riferimenti sorgente puntuali](README.md).

## Meccanismo nativo
TRecordVersion è un Int64 distinto, monotono per tabella, non un timestamp globale. TOrmTableDeleted registra le cancellazioni. Il pull nativo legge righe versionate e marcatori, li combina per versione e applica un batch. Il massimo viene ricostruito dalle righe e dai marcatori. -1 indica errore; zero è valido per una tabella vuota. Si replica lo stato, non un log completo di ogni evento: aggiornamenti intermedi possono essere accorpati. Il push usa un canale bidirezionale, catch-up e sottoscrizione con controllo versione. Disconnessioni, callback, confini transazionali e recovery non sono ancora qualificati. Scritture SQL dirette: controllo negativo, non assumere intercettazione. Versione uguale non prova durabilità, freshness, atomicità fra tabelle o consegna di eventi.

## Gate A
La proprietà di versione non è un campo ORM semplice: verifica con recupero esplicito di tutti i campi, conteggi esatti e identificativo SQLite runtime. Il paging misto è escluso da A: le query limitate su righe e cancellazioni sono separate; la gestione del watermark richiede una prova dedicata.
Due file SQLite privati in un processo, un solo writer, fixture sintetica piccola, nessun accesso concorrente. Pull nativo senza paginazione. WAL/FULL, nessuna garanzia contro perdita di alimentazione. Ogni nodo possiede server e DB temporaneo, ORM nascosto e ruoli espliciti. Verifiche: vuoto, insert, update ripetuti, lettura stale prima del pull, delete anche delle ultime righe, ID/payload/versione, ripetizione idempotente, bypass SQL, rifiuto dei ruoli incompatibili e autoreplica. Nessun trasporto, failover, read model o benchmark in A.

```bash
export LAB_MORMOT_SHA=18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff
bash scripts/qualify-scale-02a.sh
```
Impostare MORMOT_DIR e FPC_BIN secondo la toolchain esistente. Il runner mirato conserva revisione effettiva, SQLite version/source ID, assert, HeapTrc, exit status, archivio e SHA256 anche se la compilazione fallisce. Log nativo o HeapTrc mancanti impediscono PASS. Non attenuare il gate per ottenere PASS. B: lifecycle, restart, trasporto, paging e freshness; C: proxy; D: read model residente; E: HA. Nessuna modifica ai prodotti.

## Risultato eseguito
[Evidenze](../../docs/evidence/2026-12-14-scale-02a.it.md): 56/56 assert, HeapTrc zero, SHA256 archivio verificato indipendentemente, SQLite 3.54.1 alt1. Due file SQLite nello stesso processo; trasporto, restart, paging e HA non qualificati.


## Revisione dell'algoritmo rinviata

La revisione più ampia del pull e del watermark è documentata in [REPLICATION-ALGORITHM-REVIEW.it.md](REPLICATION-ALGORITHM-REVIEW.it.md) ([English](REPLICATION-ALGORITHM-REVIEW.md)). È un'analisi statica: il caso dei gruppi con la stessa revisione al confine del chunk e la race sullo snapshot del Master richiedono ancora test dedicati. Il seguito è rinviato. Questo studio della replica ORM è distinto da RESTMEMORY C4 / TrackChangesAndFlush.
