# Lab 54C5 — EP01-A6A WaitFor e lifecycle

TEST_VERIFIED nello scope A/B osservato. [English](README.md). Stessa baseline bf51968f e patch congelata cd41c08c.

Il peer sintetico scrive FIRST, attende il rilascio del chiamante, scrive SECOND sullo stesso stream e OTHER sull'altro, poi exit 7. Evento manual-reset per osservare la prima callback prima di WaitFor(100); il processo non può completare prima del rilascio. L'evento non dimostra da solo che l'eccezione abbia terminato l'unwinding. Verifiche solo dal chiamante dopo join.

4 metodi: TimeoutThenSuccess (18 assertion), TimeoutThenFault (14), BothFaultsStdoutFirst (14), BothFaultsStderrFirst (14), totale 60. Timeout reale, processo attivo prima del rilascio, terminazione naturale exit 7, due attese completate (seconda con timeout zero), buffer non duplicati, nessuna reinvocazione dopo fault e verifica indipendente waitpid/ECHILD dopo Free del figlio primario.

Il candidato deve riportare la stessa eccezione a ogni attesa completata. Con doppio fault si verificano entrambe le iniezioni e la priorità stdout dell'implementazione congelata, anche se stderr è fallito per primo. È una caratterizzazione, non una scelta definitiva di API; le callback sono seriali, non simultanee. L'upstream non raggiunge la seconda callback dopo il primo fault. LAB_EP01_EXPECT=official/candidate per gate espliciti. Conservare quattro EP01_A6_RESULT e metadati. Verifiche generali su discendenti, descriptor e piattaforme non coperte; prestazioni e ripetizioni separate. Nessuna modifica patch o prodotti.

[Evidenza A6A](../../docs/evidence/lab54/54c5-process-wait-lifecycle/qualification.md). A6B ripete le suite esistenti con profili e conteggi esatti: [script](../../scripts/lab54-ep01-repeat.sh).
