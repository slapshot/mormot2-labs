# Roadmap

## Baseline HTTP per lo scaling

HTTP-BASE-01 ha recuperato i Lab 15 e 16 e qualificato il runner loopback condiviso. Le misure costituiscono la baseline per la prossima campagna di scaling. Il registro del laboratorio riporta lo stato del consolidamento Git. [Evidenze](evidence/2026-12-13-http-base-01.it.md) · [Avanzamento](../labs/15-http-benchmark/PROGRESS.md) · [Roadmap scaling](research/SCALE-00.md)

MM-REQUAL-01 ha qualificato su Omarchy il confronto degli allocatori del Lab 24 con regressioni native, ownership cross-thread, churn con insieme vivo fisso e controlli dei leak separati. Restano aperti la replica Debian 13 e il confronto HTTP per singolo servizio. [Evidenze](evidence/2026-12-13-mm-requal-01.it.md) · [Registro dei gate](../labs/24-memory-allocators/PROGRESS.it.md)

41–43: ricerca/ordinamento, indice ordinato, coda con priorità (sorgenti candidati, NON ESEGUITI).

44: collisioni hash e rehashing; 45: radix tree; 46: Bloom filter; 47: coda concorrente; 48: readers-writers e contesa; 49: skip list e alberi bilanciati; 50: memory pool e località cache; 51: delta compression; 52: archivi e alternative con licenze verificate.

Non duplicare Lab 18–24, 30 e 31. Prima verificare il codice upstream pinned. Nessuna importazione di codice esterno senza licenza verificata, nessuna misura dichiarata senza benchmark locali.

## Lab 44 — Isolamento MVC-App

Gate headless nativo candidato con riuso del core della control room. Qualificare al pin; poi valutare parità adapter di persistenza ed eventi tipizzati soltanto ai confini necessari.

## SCALE-01 — baseline funzionale locale qualificata fino a C2

HTTP/catalogo residente, letture concorrenti, analytics ASYNC/DURABLE e recovery dopo crash del processo. [Evidenze C2 verificate](evidence/2026-12-13-scale-01c2.it.md). Screening e confronto storage A erano esplorativi, non capacità sostenuta. La campagna verticale è stata successivamente chiusa senza qualificare un rate DURABLE sostenibile; vedi il registro verticale. [Registro](../labs/scale-01-vertical/PROGRESS.md).

## SCALE-02 — prima la replica nativa
Ricerca verticale chiusa con capacità DURABLE non qualificata; non ripetere D5/D5E invariati. A sorgente esaminato / candidato / NON ESEGUITO; [laboratorio e sequenza](../labs/scale-02-horizontal/README.it.md). B lifecycle, C HAProxy, D read model, E confini HA.

SCALE-02A eseguito: [PASS funzionale locale](evidence/2026-12-14-scale-02a.it.md), 56/56, HeapTrc zero; prossimo B1. Nessuna qualifica remota o HA.

SCALE-02B1: [lifecycle PASS, paging misto FAIL](evidence/2026-12-15-scale-02b1.it.md); riproduzione B1-R1 diretta prima del trasporto.


SCALE-02B1-R1: runtime ORM diretta sul pin `18b2c462` conferma la divergenza (22/368 fallimenti; limit 0/3 PASS, 1/2 FAIL). Il runtime sul master upstream selezionato `4bc5260` conferma lo stesso difetto ORM diretto: 22/368 fallimenti; limit 0/3 PASS, 1/2 FAIL; HeapTrc zero. Il runner corretto ha collegato gli asset statici locali ignorati da Git nel worktree isolato. [Evidenze](evidence/2026-12-15-scale-02b1-r1.it.md). Pin e master selezionato sono entrambi affetti. La successiva revisione del sorgente è documentata nell'[analisi della replica ORM](../labs/scale-02-horizontal/REPLICATION-ALGORITHM-REVIEW.it.md); il seguito di SCALE-02 è rinviato. Nessuna patch upstream inviata.
