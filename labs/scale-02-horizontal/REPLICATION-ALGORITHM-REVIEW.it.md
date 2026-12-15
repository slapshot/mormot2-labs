# SCALE-02 — Revisione dell'algoritmo di replica ORM

**Stato: SOLA REVISIONE STATICA DEL SORGENTE — RINVIATA (15/12/2026).** Questa analisi non ha prodotto modifiche al framework, build, test nativi, benchmark, prove di trasporto o patch upstream.

La revisione riguarda il percorso di pull della replica ORM Master/Slave, in particolare **TRestOrmServer.RecordVersionSynchronizeSlaveToBatch**. È un filone distinto da RESTMEMORY Lab 53 C4, che studia **TRestStorageInMemory.TrackChangesAndFlush**. Le due indagini non vanno confuse né accorpate.

## Baseline sorgente

Sorgente upstream mORMot2 esaminato al commit [bc7ee7cdfb049f7a72858faacfe749cb41928953](https://github.com/synopse/mORMot2/commit/bc7ee7cdfb049f7a72858faacfe749cb41928953), versione 2.4.18760 (15/12/2026).

Sorgenti pertinenti:
- [ORM server: contatori, tombstones e merge del pull](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/orm/mormot.orm.server.pas)
- [SQLite ORM: MainEngineUpdateField](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/orm/mormot.orm.sqlite3.pas)
- [REST server: RecordVersionHandle e configurazione push](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/rest/mormot.rest.server.pas)
- [Implementazione callback SOA](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/src/soa/mormot.soa.server.pas)
- [Test upstream: TestMasterSlaveRecordVersion](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/test/test.orm.sqlite3.pas)
- [SAD Capitolo 12 — change tracking e versioning](https://github.com/synopse/mORMot2/blob/bc7ee7cdfb049f7a72858faacfe749cb41928953/docs/mORMot2-SAD-Chapter-12.md)

## Risultati supportati dal sorgente

1. **Contatori di revisione per tabella.** TRecordVersion è un tipo distinto basato su Int64. Il server mantiene la revisione corrente per tabella ORM: non è un timestamp né un identificativo globale di transazione.

2. **Tombstones e ordine del modello.** TOrmTableDeleted registra le cancellazioni usando un ID che incorpora l'indice della tabella. Il metodo di pull calcola separatamente tableindex locale e sourcetableindex del Master, poi rimappa il marcatore per il modello locale. I due modelli non devono quindi avere lo stesso ordine delle tabelle; le classi ORM interessate devono essere presenti in entrambi.

3. **Due letture limitate separatamente e poi unite.** Il pull legge i record aggiornati con un predicato equivalente a RecordVersion > watermark ORDER BY RecordVersion e, con una seconda query, i marcatori di cancellazione. MaxRowLimit viene applicato separatamente a entrambi i risultati. Il metodo fonde poi i due flussi per revisione in un TRestBatch e avanza il watermark restituito mentre consuma gli elementi. È il punto interessato dal difetto di paging già rilevato in B1.

4. **Un aggiornamento massivo di campo può assegnare la stessa revisione a più record.** In SQLite, MainEngineUpdateField raccoglie prima gli ID interessati. Per una tabella versionata, l'UPDATE SQL multi-record calcola un solo valore RecordVersion e lo assegna a tutte le righe selezionate. Record distinti possono quindi condividere legittimamente la stessa revisione.

   **Rischio nel paging:** se un pull limitato interrompe un gruppo di record con la stessa revisione, il primo record restituito può portare il watermark a quella revisione. Il pull successivo usa il predicato stretto RecordVersion > watermark, quindi gli altri record con la stessa revisione non sono più selezionabili. Il rischio deriva dai percorsi sorgente esaminati, ma questo specifico caso al confine del chunk **non è ancora stato isolato in un test di regressione dedicato nei Labs**. Non va dichiarato come causa già dimostrata di tutti i fallimenti B1-R1.

5. **Lookup di esistenza per ogni record nel merge.** Per gli aggiornamenti incrementali, l'implementazione corrente chiama OneFieldValue(Table, 'ID', ...) durante l'elaborazione di ogni record per scegliere Add oppure Update. È un potenziale costo N+1. È un candidato di ottimizzazione solo dopo aver stabilito e misurato la correttezza.

6. **Il Push protegge la transizione catch-up/sottoscrizione.** RecordVersionSynchronizeSlaveStart ripete il catch-up via pull, poi tenta la sottoscrizione con la revisione raggiunta. Il Master rifiuta una revisione ormai obsoleta e lo Slave ripete catch-up e sottoscrizione. Questa protezione va preservata nello studio del percorso real-time.

## Ipotesi da riprodurre

- **Race sullo snapshot del Master:** record aggiornati e tombstones vengono ottenuti con chiamate distinte al Master; nel metodo esaminato non è visibile uno snapshot di lettura condiviso per entrambe. Un aggiornamento concorrente dopo la prima query e una cancellazione successiva visibile alla seconda potrebbero far avanzare il watermark oltre un aggiornamento assente dal primo risultato. È un'ipotesi derivata dal sorgente, non un difetto riprodotto. Serve un test deterministico con barriere.
- **Consistenza fra tabelle:** il cursore è per tabella. La convergenza per tabella non dimostra replica atomica multi-tabella né un Unit of Work distribuito.
- **Optimistic concurrency:** il campo versione può essere usato come token di concorrenza, ma la sola presenza di TRecordVersion non significa che ogni aggiornamento ORM obsoleto venga rifiutato automaticamente. Va verificato il contratto di confronto applicativo.

## Evidenze esistenti e test rinviati

Il registro Labs attuale documenta B1 lifecycle PASS, mixed paging FAIL e riproduzione ORM diretta B1-R1 sia sul pin registrato sia sul master upstream selezionato: 22/368 fallimenti, limiti 1/2 non superati e 0/3 superato. Vedi [evidenza B1-R1](../../docs/evidence/2026-12-15-scale-02b1-r1.it.md). Quell'evidenza resta il riferimento per i test realmente eseguiti; questo documento aggiunge risultati di analisi statica, non nuovi risultati sperimentali.

Quando riprenderemo SCALE-02, i test più utili saranno:
- aggiornamento multi-record con stessa revisione diviso dal confine di un chunk;
- limiti 1 e 2 con update e tombstones intercalati;
- mutazione deterministica del Master fra la lettura degli aggiornamenti e quella dei tombstones;
- percorsi BatchUpdate e catch-up ripetuto;
- race catch-up/sottoscrizione Push, disconnessione e riavvio;
- solo dopo la correttezza, misura del lookup per-record e delle alternative.

## Decisione e ordine di ripresa

La campagna è **rinviata su decisione dell'operatore** mentre sono attivi progetti prioritari. Non sono previste scadenze né esecuzioni in background.

Alla ripresa:
1. Riprodurre il rischio dei gruppi con la stessa revisione separatamente dal caso B1-R1 già esistente.
2. Definire un contratto di paging sicuro per il watermark. Le alternative da valutare includono completare l'intero gruppo di revisione anche quando supera il limite nominale, oppure usare un cursore composto come (RecordVersion, ID). Assegnare una revisione distinta a ogni record è un'altra direzione possibile, ma modifica costo e semantica delle scritture e non va considerata compatibile senza verifica. Nessuna soluzione è stata ancora scelta.
3. Riprodurre o respingere l'ipotesi di race sullo snapshot del Master.
4. Qualificare la correttezza B1 prima di iniziare il pull HTTP inter-processo B2; soltanto dopo procedere con Push/reconnect e con i successivi gate proxy/read-model/HA.
5. Misurare la rimozione del costo N+1 e le altre ottimizzazioni soltanto dopo aver stabilizzato il contratto di correttezza.

Questa revisione rinviata non comprende modifiche a Heartbeat, integrazione nei prodotti, patch upstream o merge nei branch Labs dev e main.
