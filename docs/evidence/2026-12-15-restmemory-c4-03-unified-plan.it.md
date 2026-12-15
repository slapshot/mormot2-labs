# RESTMEMORY-C4-03 — Comparazione unica a sei varianti

**Stato: PIANIFICATA / RUNNER IN PREPARAZIONE. Questo gate non ha ancora eseguito nuovi benchmark.**

## Obiettivo

Eseguire una sola campagna controllata confrontando la baseline ufficiale e tutte le successive varianti:

1. Baseline ufficiale mORMot2
2. C1 — snapshot trattenuto e risoluzione esplicita
3. C2 — allocazione dell'array risultati in base alle operazioni effettive
4. C3 — ricerca anticipata del primo record dirty / percorso clean-flush
5. C4-01 — estrazione strutturale di capture, send/validation e completion
6. C4-02B — riutilizzo del prefisso verificato pulito nei cicli Update parziale e clear

Lo scopo è sostituire i confronti fra sessioni diverse con un esperimento unico, sullo stesso host, con la stessa toolchain, lo stesso sorgente di test e confronti paired. Nessun risultato delle campagne precedenti sarà aggregato a questa.

## Revisioni framework immutabili

Repository: slapshot/mORMot2, branch utilizzato per il clone sorgente: research/restmemory-c4-02b.

| Variante | Commit | Parent | Git blob di storage.pas |
|---|---|---|---|
| Originale | 80bfb37efa3dadca3d91ba789af220b55e46dc87 | 6289463a555345c5dd835e5d193e546c6c55d656 | e68fd81994b651cfa17a28d19fb7f5ee907b70f2 |
| C1 | 0b6e475c8411e7528cd336cc32c22faa8b68553d | Originale | a3be6b4822a47cf6b6a20117a0125552072019b0 |
| C2 | 83dcba688640c8632d0f9fa082faab9ed1ce5f8e | C1 | de52aef406dc1e6ca006a54eb461497d0513a610 |
| C3 | e2b75fd6530e1cbe865f0d740ac51875595d7bd0 | C2 | 0c2fe911ec00be86a58974a050f9bae614b66fa7 |
| C4-01 | 724ad6d540561ebf7f5136f9fc1cbd7041fd6a07 | C3 | 81fad3608b057f47b2415cb866b0e97faabfad0e |
| C4-02B | 4057ba7ec219c60e0e183d0115647e35c4698cb1 | C4-01 | e997c78c39fafbdb66f9f77303f0a13a23e4b7f3 |

La comparazione GitHub conferma che ogni candidato è esattamente un commit dopo il proprio parent e che ogni passaggio modifica soltanto src/orm/mormot.orm.storage.pas. Il runner deve ricontrollare parent chain e blob sorgente prima della compilazione.

## Sorgente Labs immutabile

- Repository: slapshot/mormot2-labs
- Branch che contiene la campagna C4-02B qualificata: feature/lab-restmemory-c4-02b
- Commit del sorgente test/benchmark: 05858a54e9f58eb3ce92b327a66bb7d2e0046190
- Git blob main.pas del Lab 53E: 3cee0cf50d51614224844df5231530e8c16aa1d9
- Git blob scripts/build-labs.sh: 8a47437f81f35d1ba9f09fd7200ebce2d44f3400
- Lab: 53e-restmemory-tracking
- Entry point di compilazione: scripts/build-labs.sh

Questa revisione contiene i probe native e il benchmark flush con oracoli SQL indipendenti. Il nuovo runner e il summarizer sono mantenuti sul branch dedicato alla campagna, mentre il sorgente misurato del Lab resta fissato al commit indicato.

## Ambiente fissato

- Omarchy Linux x86-64, AMD Ryzen 9 6900HX
- FPC 3.2.5; hash fissati del launcher e di ppcx64
- SQLite dinamico 3.54.1 alt1; source ID esatto e SHA-256 della libreria verificati
- Memory manager RTL per i benchmark Lab
- O2 per tutti e sei i binari benchmark
- Nessuna define LAB_RESTMEMORY_C1 nei binari prestazionali; define di compilazione identiche per tutte le sei varianti
- Oggetti statici di supporto fissati; OpenSSL 4.1.1 per la suite headless ufficiale
- Build e processi benchmark sequenziali; nessuna compilazione FPC/Lazarus concorrente
- Processo nuovo per ogni campione; storage sorgente e destinazione SQLite nuovi per ogni processo benchmark

Il runner interrompe il gate in caso di mismatch del compilatore, source ID SQLite, hash delle dipendenze, commit sorgente, blob, diff inatteso o libreria runtime mancante.

## Gate di correttezza

### Suite headless ufficiale mORMot2

Compilare ed eseguire la stessa suite headless ufficiale di 21 gruppi su tutte e sei le revisioni framework, usando la stessa configurazione O3, SQLite dinamico e percorsi runtime brevi. Confrontare nomi dei gruppi, fallimenti per gruppo, asserzioni complessive, exit status e terminatore di successo. I totali delle asserzioni possono variare nei test temporali/concorrenti; sono richiesti zero fallimenti e inventario dei gruppi identico.

### Probe native tracking/lifecycle del Lab 53E

Eseguire tutti i 13 probe qualificati su C1, C2, C3, C4-01 e C4-02B, sia in debug/HeapTrc sia nel profilo test ottimizzato O2:

- 427 asserzioni per variante/profilo
- 5 varianti × 2 profili × 13 probe = 130 esecuzioni
- 4.270 asserzioni attese
- 65 report HeapTrc debug, tutti senza blocchi non liberati

La baseline originale è coperta dalla suite headless ufficiale e dalle riproduzioni dei difetti già documentate. I probe di recovery specifici di C1 non vengono applicati impropriamente alla baseline precedente a C1.

Il benchmark prestazionale esegue oracoli SQL di destinazione per tutte le varianti e tutte le fasi misurate.

## Disegno del benchmark unificato

Cardinalità: 1.000 / 10.000 / 100.000 record residenti.

Workload:
- Insert di N record
- Sparse update dell'1% iniziale
- Dense update del 100%
- Singolo record dirty in prima, centrale e ultima posizione
- Sparse update dell'ultimo 1% dei record
- 100 flush senza modifiche
- Peak RSS del processo (VmHWM)

Per ogni cardinalità:
- Un blocco warmup, escluso dalle statistiche
- 24 blocchi misurati abbinati
- Tutte e sei le varianti eseguite una volta in ogni blocco
- 12 ordini di esecuzione bilanciati: sei rotazioni cicliche dell'ordine diretto e sei dell'ordine inverso; ogni permutazione ripetuta due volte
- I sei ordini delle fasi first/middle/last sono bilanciati indipendentemente tramite il parametro già presente nel benchmark
- L'ordine delle fasi sparse head/tail si alterna con l'ordine delle posizioni

Totale: 6 varianti × 3 cardinalità × 25 ripetizioni = **450 processi benchmark nuovi**, warmup inclusi. Ogni confronto pairwise dispone quindi di 24 osservazioni abbinate per cardinalità.

## Report

Il summarizer verifica tutti i 450 log, source ID, cardinalità, ordine delle fasi e schedule di esecuzione. Produce:

- samples.tsv — tutti i processi e le metriche
- absolute-medians.tsv — mediana assoluta per variante, dimensione e metrica
- pairwise.tsv — tutti i 15 confronti fra coppie di varianti, con percentuale paired, IQR inclusivo e conteggio faster/slower/equal
- paired-vs-official.tsv — ogni candidato rispetto alla baseline ufficiale
- paired-adjacent.tsv — effetto incrementale di C1, C2, C3, C4-01 e C4-02B

Una percentuale paired negativa indica un costo inferiore/maggiore velocità. Le mediane sono calcolate sui 24 campioni misurati abbinati, non sui warmup. L'IQR è descrittivo, non un intervallo di confidenza. VmHWM è il picco RSS del processo, non l'allocazione di un singolo array.

Nessuna percentuale delle campagne precedenti viene moltiplicata, sommata o aggregata a questa sessione. Non viene imposto un criterio automatico di accettazione: i risultati diranno se C4-02B è un miglioramento complessivo, un miglioramento specifico per workload oppure se non conviene mantenerlo.

## Perimetro e sicurezza

- I commit framework restano immutabili e vengono checkoutati in modalità detached.
- Nessuna modifica a slapshot/mORMot2, upstream synopse/mORMot2, Labs dev o Labs main.
- Nessun merge, pull request, push upstream o integrazione prodotto.
- Log grezzi, hostname e percorsi assoluti restano nell'archivio locale delle evidenze.
- Nessuna GitHub Actions; le regole del laboratorio richiedono qualificazione FPC locale.
- Eseguire soltanto quando non è attivo un altro build FPC/Lazarus.

La campagna non è completata finché il runner non viene effettivamente eseguito sulla workstation Omarchy fissata e il suo archivio evidenze e checksum non vengono verificati indipendentemente.
