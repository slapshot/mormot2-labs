# RESTMEMORY-C4-02A — Caratterizzazione dirty-position

**Stato: IMPLEMENTATA, NON ESEGUITA.** Nessun sorgente del framework mORMot2 è stato modificato.

## Scopo

Misurare il percorso attuale di discovery delle righe dirty e capture in C3/C4 prima di scegliere un'ottimizzazione. Questo gate è esclusivamente diagnostico: non introduce un nuovo algoritmo e non dichiara alcuno speedup.

## Workload

`RunFlushBenchmark` di Lab 53E mantiene l'output originale `FLUSH_BENCH` e aggiunge `FLUSH_POSITION_BENCH`. Ogni processo usa uno storage sorgente in memoria e una destinazione SQLite nuovi.

Per ciascuna cardinalità (1.000 / 10.000 / 100.000):

1. Inserimento di tutte le righe e verifica esatta della destinazione.
2. Aggiornamento dell'1% iniziale e verifica.
3. Aggiornamento di tutte le righe e verifica.
4. Aggiornamento di una riga in prima posizione, flush e verifica di tutte le righe.
5. Aggiornamento di una riga in posizione centrale, flush e verifica di tutte le righe.
6. Aggiornamento di una riga in ultima posizione, flush e verifica di tutte le righe.
7. Aggiornamento dell'ultimo 1% delle righe, flush e verifica di tutte le righe.
8. Esecuzione di 100 flush puliti e verifica che la destinazione non cambi.

Ogni oracolo SQL controlla cardinalità esatta, ID, label e amount attesi; verifica inoltre che non resti una transazione attiva. I tempi misurano l'intera chiamata a `TrackChangesAndFlush`, non un singolo ciclo o lock isolato.

## Protocollo di confronto

- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`
- Labs: `8775b7ebad63546220f2cd6dacd86aa693be5992`
- FPC 3.2.5, O2, memory manager RTL, SQLite dinamica 3.54.1 alt1.
- Un warmup più 24 coppie abbinate per dimensione, con 12 coppie misurate C3-first e 12 C4-first.
- Report di mediane assolute, variazioni percentuali paired C4/C3 e IQR inclusivo, oltre a `VmHWM` del processo.

Il runner viene fornito inline nella conversazione ed è destinato alla creazione locale tramite heredoc Bash quotato. Mostra l'output nel foreground e impacchetta localmente le evidenze grezze; non servono script scaricati o processi in background.

## Criterio decisionale

Esaminare first/middle/last e sparse head/tail prima di scegliere un candidato. Se le differenze misurate rientrano nel rumore fra esecuzioni, non ottimizzare la scansione di discovery sulla base dell'intuizione. Valutare l'ipotesi isolata successiva soltanto dopo questo risultato. Questa caratterizzazione non autorizza modifiche framework, merge, push upstream o integrazione prodotto.
