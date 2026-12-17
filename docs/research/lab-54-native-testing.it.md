# Lab 54 — Testing nativo e sostituzione di Python

17 dicembre 2026. CANDIDATE / NOT_RUN. Sostituisce la numerazione provvisoria 53, già occupata da RESTMemory. Il numero 54 non risulta occupato nei branch remoti consultati. Baseline: ddef66a3fd82689953d3a9d405397b83c95f2f59.

Obiettivo: sostituire progressivamente le verifiche Python con suite Object Pascal/mORMot2, senza perdere copertura black-box, indipendenza degli oracoli o garanzie di isolamento. Non eliminare le suite precedenti prima di dimostrare equivalenza. Nessun Codex: modifica diretta GitHub e qualificazione locale. Nessun nuovo framework di testing.

| Lab | Argomento |
|---|---|
| 54A | Assertion, fixture e contratti minimi (3 metodi, 11 assertion attese) |
| 54B | File system, permessi, link, FIFO e file temporanei |
| 54C | Processi, CLI, stdout/stderr, exit code e deadline |
| 54D | Wire HTTP, JSON, REST, peer indipendente |
| 54E | SQLite, persistenza e oracoli |
| 54F | Eccezioni, timeout e false PASS |
| 54G | Contratti, invarianti e mutation testing |
| 54H | Correttezza concorrente delle assertion |
| 54I | Parallelismo, isolamento e prestazioni |
| 54J | Playbook applicativo |

54H e 54I seguono la conoscenza e qualificazione delle API per la migrazione. I finding statici precedenti non sono bug confermati. Nessuna modifica upstream senza evidenze e approvazione.

Riferimento applicativo iniziale: check_wire.py, check_enrollment.py, check_product_enrollment.py dell'Agent remoto. Conservare tutte le verifiche Python finché le native non sono qualificate. La working tree locale può differire. Il Lab 54A non sostituisce ancora alcun test applicativo.

[English: acceptance criteria, source references and application mapping](lab-54-native-testing.md).

[Evidenza 54A](../evidence/2026-12-17-lab54a.md) · [Ricognizione capacità e correttezza](lab-54-capability-review.md). 54B candidato; lettura limitata in 54B2. Verificare sempre upstream, estensioni, test ufficiali e limiti delle API.

[Indice evidenze e raccolta](../evidence/lab54/README.md). 54A e 54B PASS riportato dall'operatore (31 assertion); riproduzione con pin e log integrali da registrare.

54B2: [lettura su descrittori](../../labs/54b2-bounded-file-read/README.it.md), candidato 22 assertion. Nessun codice prodotto importato. Prossimo: 54C TExternalProcess.

54B2 PASS riportato dall'operatore: 22 assertion, totale campagna 53. [54C TExternalProcess](../../labs/54c-native-external-process/README.it.md) candidato, 34 assertion.

54C PASS riportato dall'operatore, 34 assertion, totale 87. [54C2 callback e EP-01](../../labs/54c2-process-callbacks/README.it.md) candidato, 13 assertion; PASS del probe distinto dall'esito dell'ipotesi.

54C2: [evidenza EP-01](../evidence/lab54/54c2-process-callbacks/qualification.md), 13 assertion PASS (totale 100 / 19 metodi). Output troncato con exit 0 osservato una volta. Pin reale e ripetibilità da verificare prima di 54C3; contratto callback aperto.

## Campagna concorrenza anticipata

54H/I precedono la conversione massiva Python. [H1](../../labs/54h1-native-concurrent-assertions/README.it.md), [H2](../../labs/54h2-native-thread-modes/README.it.md), [H3](../../labs/54h3-native-task-scaling/README.it.md); I1 confronta 1/2/4/8 processi su otto suite precompilate per tre round con directory e HeapTrc separati. [Script](../../scripts/lab54-mt-campaign.sh) con colori, tempi, provenienza e archivio analisi. Baseline ufficiale congelata, senza patch EP01. CANDIDATE / NOT_RUN; fallimenti dei worker e attribuzione ancora da qualificare. 54D/54E restano da realizzare; nessun test Python eliminato.

Prima esecuzione MT: [evidenza parziale](../evidence/lab54/mt01-initial-campaign/qualification.md). MT01 riproduce la perdita di incrementi in 9/9 prove concorrenti: 3.243.825 su 4.300.000 Check diretti previsti. Controllo singolo e aggregazione dal chiamante riusciti. MT02 OFF 15/15 e HeapTrc PASS. Interruzione per filtro dei marker troppo restrittivo, corretto e verificato sul log; riesecuzione integrale pendente. MT02 ON, MT03 e I1 NOT_RUN. Attribuzione errori worker da qualificare.

Campagna MT completa: [report](../evidence/lab54/mt-complete-campaign/qualification.md). 101 esecuzioni, 100 HeapTrc, 11 build. MT01 riprodotto in 18/18 prove multiworker, 74,16% degli 8,6M incrementi diretti persi. MT02 OFF/ON 15/15 ciascuno. MT03 O2 speedup mediano 6,40x a 8 worker, 6,45x a 16; I1 2,38x con otto processi isolati (96/96 esecuzioni). Risultati circoscritti al workload, non garanzia sul contatore errori. Prossimi: errori/eccezioni worker e runner negativo, poi migrazione Python. Nessuna rimozione.

## Campagna negativa H4/H5/F

Tre fixture indipendenti, 28 processi, 27 gate HeapTrc e un watchdog esterno. MT04 verifica 180 fallimenti intenzionali su 45000 Check; MT05 distingue eccezioni non riportate, controlli caller-side e attribuzione; 54F qualifica il runner reale e il lifecycle. [Script](../../scripts/lab54-negative-campaign.sh), blob bb456a956cf135736fa319eed8e42c43bccaa36b, validato con bash -n e 28 esecuzioni simulate (non test Pascal). CANDIDATE / NOT_RUN per FPC. Nessuna modifica framework o runner positivo, nessuna eliminazione Python.

Campagna negativa completata: [report](../evidence/lab54/negative-complete-campaign/qualification.md). 28 osservazioni, 27 HeapTrc, 180/180 fallimenti concorrenti rilevati ma senza attribuzione al metodo; due eccezioni non gestite nei worker con exit 0. Aggregazione dal chiamante corretta. Runner respinge zero/unmatched e fallimenti previsti. Prossimi 54D/54E, contratti/mutazione e parità Python. Archivi sempre in build/evidence/, non nella home.

Downstream e qualificazione patch MT: [strategia e revisioni](mormot2-downstream-native-testing.md). [MT06](../../labs/54h6-native-task-context/README.it.md) + H1/H4/H5/F, 30 esecuzioni per profilo, 29 HeapTrc, watchdog; script verificato con fixture simulate, compilazione Pascal pendente. Nessuna adozione produttiva.

A/B patch MT completato: [report](../evidence/lab54/mtpatch-ab/qualification.md). 120 osservazioni, 116 HeapTrc, 20 compilazioni; contatore esatto, attribuzione, eccezioni e riuso verificati. Proseguire con regressione positiva breve e conversione componenti, senza ampliare la ricerca.
