# Lab 54C4 — EP01-A4 drain delle pipe

TEST_VERIFIED nello scope A/B osservato; lifecycle generale e qualificazione multipiattaforma aperti. [English](README.md). Stessa patch congelata cd41c08c e upstream bf51968f. Il peer sintetico emette FIRST, attende ACK, scrive 2 MiB di byte zero sullo stream selezionato e 2 MiB sull'altro, poi marker DONE. Verifica esatta del contenuto binario. La capacità reale delle pipe non è misurata.

4 metodi: controlli stdout/stderr (13 assertion ciascuno), fault stdout/stderr (8 ciascuno), 42 totali. Candidato: stream opposto completo, eccezione specifica con nome dello stream, exit figlio zero, marker, nessun cleanup forzato. Ufficiale: timeout reale atteso, figlio ancora attivo, marker assente, nessun output opposto, cleanup esplicito e status negativo del segnale. In caso di esito differente il gate fallisce. Il valore wait=-1 del candidato dopo eccezione è invece il valore iniziale.

WaitFor 5 s; in caso di processo ancora attivo, Kill del solo processo/gruppo sintetico posseduto e attesa limitata. Watchdog esterno già presente. Nessuna assertion concorrente. Verifiche su discendenti, callback bloccanti e altri aspetti del lifecycle separate. LAB_EP01_EXPECT=official/candidate per i gate espliciti, default characterize. Conservare EP01_A4_RESULT e metadati. Nessun aggiornamento dei pin dei prodotti o patch.

[Evidenza EP01-A4](../../docs/evidence/lab54/54c4-process-pipe-drain/qualification.md): 42/42 ciascuno, HeapTrc zero, timeout del figlio in upstream e terminazione naturale nel candidato con stream opposto completo ed eccezione specifica. Nessun claim prestazionale.
