# Lab 53 — Qualificazione del framework di testing nativo

Data: 17 dicembre 2026. Stato: SOURCE_REVIEW_PARTIAL / NOT_RUN.
Baseline Labs: ddef66a3fd82689953d3a9d405397b83c95f2f59.
Upstream: bf51968f4862d197727495dcf264783830fbb0d8.
Riferimento storico: 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff.
[English: source review, permalink e roadmap](lab-53-native-testing.md).

## Obiettivo

Qualificare il framework esistente senza crearne uno alternativo. Derivare le prove dai contratti, utilizzare oracoli indipendenti e separare osservazioni statiche da risultati sperimentali. Conservare la copertura esistente. Nessuna modifica alle dipendenze dei prodotti.

Proponiamo il Lab 53 come famiglia di incrementi: l'indice dev arriva al 44, mentre la roadmap riserva fino al 52. Confermare l'inventario sul tree reale prima di creare programmi.

## Risultati preliminari

- TSynTests.Run invoca classi e metodi published sequenzialmente. Run può eseguire in background; RunTask/RunTasks usano il pool condiviso del runner, nominalmente 16 thread adattati da ThreadCountAdjust. Il numero di task non è il numero di worker.
- Check incrementa fAssertions senza sincronizzazione esplicita, mentre TestFailed protegge la registrazione degli errori. Possibile perdita di incrementi concorrenti: ipotesi da riprodurre, non bug confermato.
- FailedCount e AssertionsFailed hanno semantiche diverse; eccezioni possono incrementare il primo senza il secondo. Qualificare anche suite vuote, filtri senza corrispondenze e attribuzione dei fallimenti.
- Il runner dispone di Setup, Prepare, MethodSetup, MethodCleanUp e CleanUp. CleanUp viene chiamato nel percorso normale e nel distruttore. MethodSetup precede il try/finally: verificare i percorsi di eccezione e la ripetibilità del cleanup.
- L'attesa implicita del pool non verifica il risultato Boolean. Il timeout non va confuso con cancellazione o completamento.
- Il runner locale lab.native.runner.pas già verifica Run, Assertions > 0, AssertionsFailed e FailedCount. Conservare questa base; aggiungere la verifica della copertura dei metodi solo dopo qualificazione.
- Le suite ufficiali dei lock impiegano eventi e contatori indipendenti dei worker: modello utile per i nostri test.

Tutti i locator, le revisioni e i riferimenti primari sono nella [versione inglese](lab-53-native-testing.md).

## Roadmap e criteri di accettazione

| Incremento | Evidenza richiesta |
|---|---|
| 53A Architettura | Traccia esatta del lifecycle, RTTI, filtri, conteggi, inventario API, UML. |
| 53C Concorrenza | Thread ID, sovrapposizione tramite eventi, modalità diretta/background/pool, task e worker distinti. |
| 53D Assertion concorrenti | Conteggi indipendenti esatti, ID univoci, fallimenti attesi, confronto diretto/post-join e contributi delle API di scheduling. |
| 53E False PASS | Fallimenti intenzionali, eccezioni, filtri, suite vuote, timeout, segnali, exit code e deadline esterna. |
| 53B Oracoli | Vettori indipendenti, contratti, fake clock e implementazione deliberatamente errata intercettata. |
| 53F Lifecycle | Join prima del rilascio, ripetizioni, HeapTrc, thread, processi e risorse OS. |
| 53G Isolamento | Task interni e processi separati; porte, DB, directory e log isolati. |
| 53H Prestazioni | Benchmark release ripetibili distinti da debug/HeapTrc, tempi e risorse. |
| 53I Mutation testing | Mutazioni sintetiche classificate KILLED/SURVIVED/EQUIVALENT/INVALID/NOT_RUN. |
| 53J Playbook | Regole native-first con revisione verificata, matrice requisiti e rischi residui. |

Ordine: A → C → D → E, poi gli altri incrementi. Implementare inizialmente solo A. Riutilizzare testing-native e i Lab 18–20, 24, 28, 29, 37 dopo averne esaminato il codice. Registrare nuove suite native nello script esistente. Nessun nuovo framework di testing. Python o supervisore esterno soltanto per responsabilità realmente esterne o oracoli indipendenti.

Gate: pin, compilatore, flag, metodi attesi/eseguiti, conteggi, errori, exit code, log, HeapTrc e oracolo. Nessun PASS senza esecuzione. Eseguire i probe sulle due revisioni in ambiente locale isolato, senza alterare i pin dei prodotti.

Restano aperti: inventario completo del tree, eccezioni dei pool, dipendenze OS/RTTI/log, diff storico, ulteriori esempi ufficiali, verifica della biblioteca e dello stato locale. Nessuna issue o PR upstream senza approvazione.
