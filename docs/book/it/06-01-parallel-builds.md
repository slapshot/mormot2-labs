# 6.1 — Compilazione parallela: dalla latenza al throughput

[English](../en/06-01-parallel-builds.md) · [Evidenze e riproduzione](../../evidence/2026-12-09-upstream.it.md)

## Il problema ingegneristico

Una raccolta di programmi indipendenti condivide compilatore e sorgenti in sola lettura, ma ogni programma produce il proprio eseguibile e le proprie unità compilate. Il ciclo sequenziale lascia inutilizzata gran parte della CPU. Senza cambiare compilatore o applicazione, cambiamo l'orchestrazione: ogni compilazione è un job, al massimo P job sono concorrenti, gli esiti confluiscono in un rapporto autorevole. L'indipendenza è un prerequisito, non una conseguenza del parallelismo. Un grafo di dipendenze con input generati condivisi richiede ordinamento topologico o barriere esplicite.

## Disegno e invarianti

Il coordinatore individua i programmi, registra la revisione effettiva del checkout ufficiale mORMot2 e il compilatore, valida gli input e possiede la matrice. Ogni worker avvia un processo compilatore attraverso l'adapter di build esistente; possiede directory temporanea di lavoro e output distinti. Restituisce un record risultato con identità job, durata wall, exit code e percorso log. Nessuna cache di unità compilate condivisa e scrivibile. Il coordinatore attende tutti i job ammessi prima della fase successiva. Il lock esclusivo riguarda le altre istanze del runner, non strumenti estranei. Exit code non zero o eseguibile mancante implicano fallimento.

```text
Coordinatore -> pool limitato -> adapter build -> processo compilatore
             <- risultato / exit code / durata / log -----------------|
Coordinatore -> rapporto aggregato (JSON + console)
```

Basta la libreria standard Python: ThreadPoolExecutor coordina subprocess.run, perf_counter misura il tempo e tempfile isola i file temporanei del linker. I thread Python orchestrano processi esterni CPU-intensive; il lock dell'interprete non serializza i processi compilatore. Il pool assegna lavoro appena un worker si libera, non a blocchi rigidi. Il runner è specifico per l'adapter del repository e flock Linux: per adattarlo ad altri progetti verificare isolamento, comandi e dipendenze.

## Misura

Per N job indipendenti, makespan T(P) è il tempo wall necessario a terminare tutti i job con P worker. Speedup S(P)=T(1)/T(P), efficienza E(P)=S(P)/P. La singola compilazione può rallentare per contesa mentre migliora il throughput N/T(P). Non sommare le durate dei worker per ottenere il makespan.

Misura su Ryzen 9 6900HX, 8 core fisici/16 thread logici, 61 build debug complete per configurazione:

| P | T(P), s | S(P) | E(P) |
|---:|---:|---:|---:|
| 1 | 417,55 | 1,00 | 100% |
| 4 | 124,46 | 3,35 | 83,9% |
| 8 | 75,81 | 5,51 | 68,9% |
| 12 | 65,27 | 6,40 | 53,3% |

A 12 worker il tempo wall diminuisce dell'84,37%. Da 8 a 12 il guadagno marginale è solo 10,54 s. Cache condivise, banda memoria, I/O, SMT e limiti energetici/termici sono contributori plausibili, non isolati causalmente. La legge di Amdahl illustra il limite del lavoro seriale a carico fisso; qui incidono anche contesa e job eterogenei, quindi stimare una frazione seriale non dimostra la causa.

## Esecuzione e interpretazione

Dalla radice del repository, impostare MORMOT_DIR sul checkout ufficiale pulito con gli oggetti non SQLite necessari e FPC_BIN su FPC 3.2.5. SQLite dinamico predefinito. Registrare la revisione reale del framework: nessun vecchio pin obbligatorio.

```bash
python3 scripts/benchmark-build.py --jobs 4 --color always
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

Per misurare usare baseline a un worker e più configurazioni, per esempio su macchina adeguatamente raffreddata --jobs 1 4 8 12 --repeat 2. Ogni fase ricompila tutti i programmi, elimina unità ed eseguibili generati e scrive log privati e results.json. Le repliche alternano l'ordine; riportare mediana e dispersione dal JSON. Non sovrapporre altre build/test; isolare i benchmark runtime. Lo script non controlla temperatura, non implementa scheduler adattivo e non dimostra correttezza runtime.

L'esperimento riportato usa una replica per configurazione, ordine fisso, cache/stato termico non controllati. Snapshot termici circa 79 °C a quattro worker e 92 °C a otto/dodici. Quattro worker sono la scelta prudenziale sulla macchina misurata. Non stressare l'hardware solo per migliorare un numero. Regressione post-parallela, replica indipendente e profiling risorse sono gate distinti.

## Esercizi

1. Perché 12 worker non significano speedup 12x e perché cresce la latenza individuale?
2. Individuare file condivisi scrivibili di un altro sistema di build prima di parallelizzarlo.
3. Confrontare wall time e somma delle durate; introdurre un fallimento controllato per verificare exit code e diagnostica.
4. Progettare una policy di ammissione sensibile alla temperatura con isteresi e memoria bounded; tenerla separata dalla misura a worker fissi. Proposta, non funzione implementata.

Sorgente: [benchmark-build.py](../../../scripts/benchmark-build.py); [evidenze riferite alla revisione](../../evidence/2026-12-09-upstream.it.md).
