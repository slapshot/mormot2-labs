# Stato corrente — RESTMEMORY-UPSTREAM-01C

## 17 dicembre — Chiusura ricerca UPDI-02

[Risultati verificati](docs/evidence/2026-12-17-restmemory-updi-02-results.md): 253 asserzioni native, dieci heap puliti, 211852761 asserzioni ufficiali, 20 processi benchmark; indexed mutazione +50,060%, totale fisso -63,701% rispetto a upstream corretto. Obiettivo mutazioni non raggiunto. Solo diagnostica; ricerca congelata, nessun altro test o merge.

## 17 dicembre — UPDI-01-R1 confronto diretto upstream completato

[Evidenze verificate](docs/evidence/2026-12-17-restmemory-updi-01-r1-results.md): exit 0, 253 asserzioni native, dieci heap puliti, 21 gruppi ufficiali / 211.840.112 asserzioni (default disabled), 20 processi fixed-mixed. Indexed: flush fisso −72,582%, totale fisso −59,576%, mixed −41,491% rispetto a upstream corretto fdf0c; disabled flush fisso +5,848%. Solo diagnostica, candidato congelato, nessun merge. Evidenze locali in build/evidence per archiviazione privata manuale. Runner 3b9fcad ripristina colori ANSI sul terminale senza alterare log grezzi.

## 17 dicembre — UPDI-01 ramo di progettazione, non implementato

[Contratto](docs/evidence/2026-12-17-restmemory-updi-01-contract.md): esperimento indipendente Stable-ID Dirty Index dalla correzione ufficiale `fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8`, preservando semantica best-effort e comportamento predefinito. C5-05 congelato. Gate iniziale: massimo 20 processi fixed-mixed a 100k, limite runtime 900 secondi, nessun 1M o matrice realistic senza revisione separata. [Bozza forum](docs/evidence/2026-12-17-restmemory-forum-followup-draft.md) non pubblicata. DESIGN / NON IMPLEMENTATO / NON ESEGUITO.

## 17 dicembre — C5-05 diagnostica 1M consolidata

[Evidenze verificate e distinzione baseline upstream](docs/evidence/2026-12-17-restmemory-c5-05-diagnostic-1m-results.md): 30 processi, 9.458 asserzioni, sei heap puliti, 35 confronti ricalcolati. Flush disabled +3,751% rispetto a C4-02B, -11,937% rispetto a R1 (5/5 più veloci); indexed -98,039% rispetto a C4-02B. C4-02B non è upstream. Conservare C5-05 come candidato diagnostico, nessuna ulteriore modifica al sorgente o campagna integrale. Restano aperti confronto diretto upstream a workload identico e analisi assembly.

## 16 dicembre — C5-04 completa, prestazioni NOT_QUALIFIED

[Decisione ed evidenze](docs/evidence/2026-12-16-restmemory-c5-04-results.md): campagna completa di 1.230 processi, correttezza nuovamente PASS, 241/408 criteri prestazionali PASS, 167 NOT_QUALIFIED (exit 3). Flush fisso indexed a 1M −98,10%, mixed total −55,57%; flush fisso disabled +15,90%. Conservare evidenze e revisioni; nessuna ripetizione integrale per cercare un PASS, nessun merge/proposta upstream-ready/integrazione Heartbeat. Rivedere dati e sorgenti prima di decidere se giustificare un nuovo candidato.

## 16 dicembre — C5-03-R1 correctness PASS; C5-04 pronta

[Evidenze verificate](docs/evidence/2026-12-16-restmemory-c5-03-r1-qualified.md): archivio jfu99Vk9, checksum verificato, 60 probe native / 20.122 asserzioni / 30 HeapTrc puliti, entrambe le suite fault complete, 21/21 gruppi ufficiali e hardened ciascuna, 423.363.009 asserzioni ufficiali complessive e zero fallimenti. R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`; AV non riprodotta e dieci allocazioni eccezione eliminate. C5-04 NON ESEGUITA. Prossimo: runner congelato `40df8bd8aad0ca6a836f019ecb5d21b930c89f5e` con `--with-c5-04`, protocollo `4e72bf9364dfab9a835e7c187058db0e2711b6bd` invariato. Nessun merge o proposta upstream.

## 16 dicembre — C5-03 primo gate FAIL; candidato R1 solo fault injection

[Evidenze e R1](docs/evidence/2026-12-16-restmemory-c5-03-r1.md): 44 log nativi, 15.017 asserzioni superate, 43 probe completate, 13 heap puliti; hardening debug disabled termina con EAccessViolation e 10 blocchi non liberati / 320 byte dopo tutte le 4.566 asserzioni superate. Il ciclo di vita speciale di EOutOfMemory nella RTL FPC spiega i dieci oggetti eccezione residui; l'AV finale richiede conferma in esecuzione. Framework R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f` modifica solo la fault injection. Protocollo emendato prima di misurare; runner `40df8bd8aad0ca6a836f019ecb5d21b930c89f5e`. Prossimo: rieseguire `--correctness-only`; C5-04 solo dopo PASS. R1 NON ESEGUITO; nessun merge.

## 16 dicembre — C5-02 crossover limitato PASS esplorativo

[Risultati verificati](docs/evidence/2026-12-16-restmemory-c5-02-results.md): 2.462 asserzioni, 70 probe native, 17 HeapTrc puliti, 84 processi benchmark, 2.232 confronti paired, replay identico dei cinque TSV. Tutti i 38 controlli scalari derivati dai criteri esplorativi predefiniti superati. A 1M random 10% flush -1,05% vs C4-02B e -21,02% vs C5-01; fixed-K flush -98,01%, mixed totale -54,74%. Nove confronti esatti dei payload superati. Il limite conservativo sacrifica vantaggi a densità intermedie. Prossimo: C5-03 hardening, fault injection, audit compatibilità e qualificazione finale con criteri predefiniti; nessun ulteriore sweep delle soglie necessario. Non qualificato per upstream/produzione, nessun merge o tag.

## 16 dicembre — candidato C5-02 crossover limitato

[Candidato e criteri predefiniti](docs/evidence/2026-12-16-restmemory-c5-02-candidate.md). Framework `abcc2ff89d44ec73b667c38a8cb06ad65ee0e552`, Lab `7a3439a74d8641a33bc0e151b490bdb64d6bc912`, runner `f58c0ffab25d46be5ad638e3a663885921bef6f3`. Cambia solo la politica di soglia (5% / limite 16.384 registrazioni); aggiunti test differenziale byte del batch e confine; confronto paired baseline/legacy/bounded a 100k e 1M opzionale. Bash/Python e replay sintetico completo PASS. Compilazione FPC e misure effettive NON ESEGUITE. C5-01 preservato, nessun merge.

## 16 dicembre — C5-01 1M PASS esplorativo

[Risultati a un milione](docs/evidence/2026-12-16-restmemory-c5-01-1m-results.md): 1.822 asserzioni, 16 heap puliti, 42 processi benchmark; replay indipendente identico per cinque TSV. Fixed-K flush -98,19%, mixed totale -57,90%, clustered sparse 0,1% flush -96,55%. Random 10% flush +28,87%, stesso binario disabled/indexed +29,64%: regressione di crossover concreta. Preservare C5-01 come riferimento esplorativo; prossimo candidato dedicato a crossover e audit residuo di correttezza. Nessuna qualificazione definitiva, tag o merge.

## 16 dicembre — C5-01 primo candidato PASS esplorativo

[Risultati verificati](docs/evidence/2026-12-16-restmemory-c5-01-results.md): 1.822 asserzioni, 16 heap puliti, 84 processi benchmark, replay indipendente dei cinque TSV PASS. A 100k e densità 0,1%, mediana paired flush -88,22% random, -93,76% clustered, -89,09% alternating vs C4-02B. Fixed combinato -68,67%, mixed totale -47,37%; costo fixed mutation +61,32% da approfondire. Prossimo: stesso candidato/runner a 1M, poi audit differenziale e qualificazione con budget predefiniti. Solo opt-in, nessuna qualificazione definitiva o merge.

## 16 dicembre — C5-01 indice dirty a ID stabili implementato

[Candidato e gate](docs/evidence/2026-12-16-restmemory-c5-01-candidate.md). Fork `f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7`; Lab `4012476f50f53d9c4a67425a41066dbfcba9f93c`; runner `a6f4bbd4514790932e497c0e12e82fc254068c78`. Opt-in esplicito, cattura sparse ordinata per slot risolti dagli ID, fallback dense, snapshot/replay C1 preservato nel design. Tre build, quattro esecuzioni del gruppo native esistente, nuovi test di ciclo di vita, confronto diretto baseline/disabled/indexed a 10k/100k. Bash/Python e replay sintetico PASS; compilazione Pascal e campagna reale NON ESEGUITE. Baseline immutate, nessun merge.

## 16 dicembre — C4-04B 1M PASS; passaggio a C5

[Evidenze e decisione](docs/evidence/2026-12-16-restmemory-c4-04b-1m-results.md): 21 processi, 1.281 asserzioni, 14 heap puliti; 216 osservazioni, 432 confronti paired; checksum e replay indipendente dei quattro TSV PASS. Stop alle campagne della sola baseline. Integrare gli obiettivi C4-04C/C4-05 direttamente nella qualificazione del candidato C5. A2 resta NOT_QUALIFIED; nessun miglioramento dirty index ancora dimostrato.

## 16 dicembre — C4-04B matrice 10k/100k PASS

[Risultati verificati](docs/evidence/2026-12-16-restmemory-c4-04b-results.md): 39 probe native, 1.281 asserzioni, 14 heap puliti, 78 processi, 864 osservazioni e 1.728 confronti paired. Checksum e replay indipendente verificati. Il prefisso clean aiuta soprattutto i cluster sparse; il flush random/alternating sparse resta più lento di Official. Prossimo: runner esistente con `RESTMEMORY_LARGE=1` (sei blocchi misurati, esplorativo). Baseline immutate.

## 16 dicembre — candidato C4-04B workload realistici

[Protocollo](docs/evidence/2026-12-16-restmemory-c4-04b-plan.md). Lab `0f1af10a1ea81e422b0b31226bca12774e68b5ef`, analizzatore `d4938bb8a637e7f5d4e50f1d0d1f1c014ac45b9e`, runner `cb3bf2371f9159d3faae38ad18ddc4e509333945`. Tre varianti congelate senza sonde, 12 scenari, matrice 10k/100k e campagna 1M separata su richiesta. Blob, sintassi Bash/Python e replay sintetico PASS; compilazione Pascal e campagna reale NON ESEGUITE. Nessuna modifica framework o merge.

## 16 dicembre — C4-04A.2-R1 diagnostico PASS

[Risultati](docs/evidence/2026-12-16-restmemory-c4-04a2-r1-results.md): 65 probe native, 2.135 asserzioni, 13 heap puliti, 52 processi; replay indipendente identico per quattro TSV. Hash eseguibile/object Clean e Disabled identici, disassemblato identico, ma tempi variabili. Macrofasi coarse/full coerenti qualitativamente; A2 resta NOT_QUALIFIED. Perf opzionale saltato. Prossimo C4-04B workload realistici senza sonde; runner non implementato. Baseline preservate.

## 16 dicembre — candidato diagnostico C4-04A.2-R1

[Protocollo a quattro varianti](docs/evidence/2026-12-16-restmemory-c4-04a2-r1-plan.md). Fork coarse `research/restmemory-c4-04a-coarse` al commit `e5b13570b25006798d046d8600084c134bf438b4`; runner R1 `8dbdaa89fcf2724b70675b3e6765e0d837850bb4`. Dodici blocchi misurati a 100k più warm-up, cinque build, 65 probe native. Disassemblato e perf opzionale; colori terminale preservati. Sintassi Bash/Python e replay sintetico verificati; compilazione e misure effettive pendenti. Baseline immutate, A2 resta NOT_QUALIFIED.

## 16 dicembre — C4-04A.2 raccolta PASS / profilazione NOT_QUALIFIED

[Risultati e prossimo diagnostico](docs/evidence/2026-12-16-restmemory-c4-04a2-results.md). SHA-256 archivio verificato, 39 probe native / 1.281 asserzioni / 13 HeapTrc puliti; 156 processi benchmark, 576 campioni fase e delta paired misurati. Replay identico byte per byte per tutti e cinque i file di risultato. 4 gruppi workload/cardinalità entro budget ±5%, 3 inconcludenti, 17 fuori. Baseline preservata. A2-R1 proposto per isolare code generation, strumentazione e confondenti ambientali prima della nuova qualificazione; non implementato. Nessuna modifica algoritmica.

## 16 dicembre — C4-04A.1-R1 PASS / candidato C4-04A.2

Archivio R1 verificato indipendentemente: 1.281 asserzioni, 39 probe native, 13 HeapTrc puliti, 18 processi benchmark. [Evidenza e protocollo A2](docs/evidence/2026-12-16-restmemory-c4-04a2-plan.md). Runner `8c15b50866032476cb954e876f441540ca23f149` e analizzatore `24242e5abd2de606c5bcddc6d44cefaffab43eef` pubblicati, sintassi e replay verificati localmente; campagna reale NON ESEGUITA. Colori ANSI solo sul terminale, evidenze grezze inalterate. 24 coppie per cardinalità, budget diagnostico ±5% per workload; raccolta riuscita non equivale a qualificazione.

## 16 dicembre — C4-04A.0 PASS; candidato C4-04A.1 pubblicato

- [Replay reporting A0](docs/evidence/2026-12-16-restmemory-c4-04a-a0.md): output operatore revisionato, tre test parser, 450 valori RSS coerenti con log grezzi, righe temporali TSV immutate, exit 0. Nessuna riesecuzione benchmark storici.
- Fork diagnostico `research/restmemory-c4-04a-profile` al commit `2fac4004ed51b94976f04affe6bb9d7043d0605a`, due commit sopra C4-02B; unica unit storage modificata. Rimuovendo i blocchi RESTMEMORY_PROFILE si ottiene il testo baseline a meno degli spazi. Nessuna ottimizzazione. Profilo locale per chiamata, ultimo campione per thread, tempi ai confini delle fasi, visite per pass completati, richieste/tempo resize expected (annidato), byte payload, calibrazione timer. Contatori parziali in caso di errore; hold comprende overhead al confine unlock; cleanup managed implicito non interamente incluso. Idle: ultimo di 100 flush.
- Lab al pin `647ded151ef4b427d32a6b883f06b847b87bf088`. [Runner smoke](scripts/qualify-restmemory-c4-04a1-smoke.sh) al commit `d26c242fdcf206bd291747c93b97f96d94ad2f98`, sintassi Bash/Python verificata, blob Git corrispondente; NON compilato/eseguito. Tre build, 39 probe native, 13 heap debug, 18 processi benchmark (due coppie misurate per dimensione). Solo esplorativo; allocatore, contesa, qualificazione completa e C5 restano aperti.

## 15 dicembre — Protocollo di profilazione C4-04A progettato

- Nuovo branch isolato dal tag Labs qualificato f4ed4ffc; entrambi i tag verificati. [Protocollo](docs/evidence/2026-12-15-restmemory-c4-04a-plan.it.md). Ispezione del sorgente: scansione posizionale, cancellazione con compattazione, helper pubblici di tracking senza lock diretto, StorageLock(false) esclusivo.
- Prossimo gate A0: replay summarizer corretto sui 450 log originali immutabili; poi A1/A2 progettazione/qualificazione sonde. Nessuna strumentazione implementata o eseguita; nessuna modifica algoritmica o merge.

## 15 dicembre — campagna unica C4-03 eseguita; PASS con correzione del report RSS

- [Risultati aggregati qualificati](docs/evidence/2026-12-15-restmemory-c4-03-unified-results.it.md): archivio RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3.tar.xz, SHA-256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7, exit 0.
- Sei suite headless ufficiali configurate, 126 esecuzioni gruppi, 1.270.069.812 asserzioni, zero fallimenti. 130 probe native, 4.270/4.270 asserzioni, 65 report HeapTrc debug puliti; 450 processi benchmark e 24 blocchi abbinati per dimensione verificati indipendentemente.
- A 100k, C4-02B vs originale: middle -27,536%, last -41,142%, sparse tail -29,854%, idle -38,882%; insert +6,864%, dense +3,299%, sparse head +27,603%, first +31,871%, picco RSS corretto +12,828%. Rispetto a C4-01 i tre guadagni posizionali/sparse-tail si ripetono in 24/24 coppie.
- Difetto del report: risultato regex a gruppo singolo troncava VmHWM a una cifra. Corretto summarizer e aggiunto test di regressione; ricalcolati indipendentemente tutti i 450 campioni grezzi; verificati i riepiloghi temporali. Archivio originale immutato, evidenze grezze private. Script corretto non ancora rieseguito sulla workstation.
- Prossimo: review del contributo e dei workload end-to-end/mutazione/lock/cancellazioni ancora aperti. Nessuna modifica framework, merge, proposta upstream o integrazione prodotto.

## 15 dicembre — Caratterizzazione C4-02A e qualificazione C4-02B completate

- Archivio C4-02A: `RESTMEMORY-C4-02A-20261215-174359-Eb0aXK04.tar.xz`; SHA-256 `05b756b8cad76a3c8a851664e8ccc33bab80911c73476f9ba5f21fe19365be66`; exit del gate 0. 150 processi benchmark (C3/C4 × 3 dimensioni × 25 ripetizioni), 24 coppie abbinate per dimensione più un warmup. Tutti i log contengono lo SQLite source ID fissato e i due record benchmark; nessun campione mancante.
- C4-01 è un'estrazione strutturale, non un'ottimizzazione. A 100k righe, variazioni mediane paired C4/C3: insert +0,493%; sparse head -0,041%; dense +1,173%; singolo first +3,512%; middle -5,072%; last -1,569%; sparse tail -2,256%; 100 flush idle -0,583%; VmHWM -0,117%. Il dense 100k ha IQR da +0,760% a +2,039% e C4 è più lento in 20/24 coppie: registrare come possibile piccolo overhead dell'estrazione, non come regressione generale.
- In C4-02A l'ordine delle fasi era fisso (first→middle→last; sparse head→tail). Le differenze assolute di posizione sono quindi confuse da cache calda/ordine e non sono accettate come prova del costo della posizione. Vedi [risultati C4-02A](docs/evidence/2026-12-15-restmemory-c4-02a-results.it.md).
- L'ispezione del sorgente mostra che, senza cancellazioni pendenti, `firstDirty` viene individuato sotto `StorageLock`; il pass Add parte già da lì, ma i pass Update parziale e azzeramento flag ripartono dall'indice zero. Il prefisso precedente a `firstDirty` rimane pulito mentre il lock è mantenuto.
- Candidato framework C4-02B: branch `research/restmemory-c4-02b`, commit `4057ba7ec219c60e0e183d0115647e35c4698cb1`. Esattamente due ulteriori `inc(p, firstDirty)` fanno partire i cicli Update e clear dal confine del prefisso verificato pulito. In presenza di cancellazioni, `firstDirty=0` e resta la scansione completa. Nessun campo, allocazione, modifica al percorso di mutazione, ai confini dei lock, all'ordine del batch o alle API.
- Branch benchmark bilanciato: `feature/lab-restmemory-c4-02b`; commit sorgente benchmark `05858a54e9f58eb3ce92b327a66bb7d2e0046190`; runner di qualificazione aggiunto nel commit `9372e557717b30d47290924a600aa537e2ed7dc5`. Sei permutazioni bilanciano l'ordine first/middle/last; l'ordine sparse head/tail si alterna. Qualificazione completata: archivio `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz` (SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`, exit 0), 1.708/1.708 asserzioni native, 52/52 esecuzioni probe, 26 report HeapTrc puliti, 150 processi benchmark e 24 coppie abbinate per cardinalità. A 100k, variazioni mediane paired: middle -38,571%, last -53,392%, sparse tail -40,279%; ciascuno migliorato in 24/24 coppie. Vedi [risultati qualificati C4-02B](docs/evidence/2026-12-15-restmemory-c4-02b-results.it.md).
- Il candidato è qualificato per questo perimetro tracking/flush ma resta isolato. Nessun merge nella baseline framework, push upstream o integrazione prodotto. Restano aperti i gate più ampi di durabilità, crash recovery e lifecycle.

## Passaggio di consegne remoto — verificato il 15 dicembre 2026

- Il branch Labs `feature/lab-restmemory-c4-02b` è pubblicato su GitHub. I risultati e il bundle audit sanitizzato sono stati committati in `d5bbc600153ff8466a27195f169b10708f4ec09b`; gli aggiornamenti successivi di handoff/provenienza sono inclusi nell'head corrente del branch; contiene sorgente C4-02B, runner, risultati e progress in italiano/inglese e bundle audit sanitizzato `docs/evidence/RESTMEMORY-C4-02B-audit.tar.xz` con relativo SHA-256.
- SHA-256 dello snapshot del runner effettivamente eseguito: `efbc2fe9455161e261a874f8aa72f1636f36bb780e820b6298b0587a15732c43`. Non è byte-identico al runner committato (`b00c4787d4016da770de33e433d9eaed9c67edbf`); la copia esatta è conservata nel bundle audit. Usare quello snapshot per riprodurre rigorosamente questa esecuzione; revisionare il runner committato prima di una nuova esecuzione.
- L'archivio completo `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz` è allegato alla conversazione ChatGPT originaria ed è stato verificato con SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`. Il bundle audit sanitizzato è la copia portabile tracciata da Git; non contiene hostname locale né percorsi home assoluti.
- Il branch predefinito Labs `main` è `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`; `dev` è `ddef66a3fd82689953d3a9d405397b83c95f2f59`. Il branch feature è intenzionalmente isolato e contiene la campagna RESTMEMORY. `dev` ha un commit aggiuntivo non presente in `main`, che modifica soltanto quattro README del Lab 44; non è stato integrato nel branch sperimentale. Non fare merge alla cieca.
- Il fork framework `slapshot/mORMot2` usa `master` come branch predefinito. Il candidato `research/restmemory-c4-02b` è online a `4057ba7ec219c60e0e183d0115647e35c4698cb1`; la baseline `research/restmemory-c4` è `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`. Il candidato è esattamente un commit avanti e modifica soltanto `src/orm/mormot.orm.storage.pas`. Non è stato integrato nel branch predefinito del fork né inviato a `synopse/mORMot2`.
- La qualificazione ha usato bare clone e worktree isolati e non ha modificato le checkout sorgenti ordinarie. L'exit 0 ha attivato la pulizia del worktree temporaneo. Nessuna pull request o merge è stata creata.
- Per riprendere da casa: fare fetch e switch a `feature/lab-restmemory-c4-02b` nel clone Labs; per il candidato framework, fare fetch del fork `slapshot/mORMot2` e switch a `research/restmemory-c4-02b`. Verificare gli SHA fissati sopra prima di ulteriori modifiche.

## 15 dicembre — Review sorgente/lifecycle C4-01C PASS

- Review di ammissione flush, ownership capture/snapshot, invio senza lock/validazione risultati e finalizzazione superata; dettagli nel [protocollo C4-01C](docs/evidence/2026-12-15-restmemory-c4-01c-plan.it.md). Discovery resta nel capture sotto un unico lock per preservare l'invariante; nessun wrapper aggiuntivo. Distruzione concorrente fuori ambito.

## 15 dicembre — Storico runner C4-01C: primi tentativi BLOCCATI, runner corretto superato

- [Runner regressione headless official/C3/C4](scripts/qualify-restmemory-c4-01c.sh) (SHA-256 `b351ca69066f9478a7121880c270d245b5ed2a4b502e03f3d3e658e020c33377`) e [protocollo](docs/evidence/2026-12-15-restmemory-c4-01c-plan.it.md). Ricompila le tre revisioni esatte con FPC 3.2.5, x64mm/O3, SQLite dinamica 3.54.1 alt1 e OpenSSL 4.1.1; esegue `mormot2tests --nontp --fullthreads` in sequenza e sotto percorsi `/tmp` corti. Richiede 21 gruppi, zero fallimenti e quadratura dei conteggi. Dopo il primo tentativo, il controllo `git diff --check` è stato reso consapevole delle terminazioni CRLF native dell'unità; verificato su un diff Git CRLF sintetico. I primi due tentativi hanno raggiunto la build ufficiale ma si sono fermati prima dei test perché mancavano i percorsi delle unità ECC/JOP. Il runner corretto aggiunge e verifica entrambe le directory; il successivo confronto completo è passato (vedere [evidenza C4-01C](docs/evidence/2026-12-15-restmemory-c4-01c.it.md)). Il runner ora mostra direttamente nel terminale foreground l'output di compilazione e test tramite `tee`, conservando gli stessi log nell'archivio delle evidenze; non servono processi in background né `tail -f`. Log grezzi locali. La suite headless ufficiale C4-01C e la review sorgente/lifecycle sono PASS; C4-01 è completato. Il prossimo passo è la pianificazione C4-02; la distruzione concorrente resta fuori ambito.

## 15 dicembre — Confronto headless ufficiale C4-01C PASS; C4-01 completato

- [Evidenza C4-01C](docs/evidence/2026-12-15-restmemory-c4-01c.it.md): official 211.886.358 asserzioni, C3 211.712.414, C4 211.634.604; 21/21 gruppi e zero fallimenti per ogni revisione; tutti gli exit 0. Durate 54,49 s / 53,15 s / 54,75 s. FPC 3.2.5, x64MM/O3, SQLite 3.54.1, OpenSSL 4.1.1; nessuna libreria runtime irrisolta. Un warning non fatale identico per build in `mormot.core.threads.pas(738,15)`.
- Entrambi gli archivi di evidenza caricati hanno superato la verifica SHA-256. Archivio confronto completo: `2b670a288a1255c19897208830645f7f4b059a65af83e0fc383435006841bc06`; archivio preflight separato: `5b8f0800796e53a7bfb4bcaca827d75bfce7533877103385e7f11cbf5ad9a5fb`.
- Review finale sorgente/lifecycle PASS: il diff official→C4 resta limitato a `src/orm/mormot.orm.storage.pas`; l'estrazione conserva le invarianti capture/send/finalizzazione. Nessuna ottimizzazione algoritmica, merge o push upstream. C4-01 è completato; il prossimo passo è progettazione/qualificazione C4-02.

## 15 dicembre — C4-01B PASS verificato

- [Evidenza C4-01B](docs/evidence/2026-12-15-restmemory-c4-01b.it.md): 1708/1708 asserzioni, 52/52 esecuzioni native, 26/26 log HeapTrc debug senza blocchi residui; quattro build C3/C4 debug/ottimizzate, exit 0. Il probe edge storico C3-R1 da 21 asserzioni e 107 nuove asserzioni edge/lifecycle superati su entrambe le revisioni. Pin FPC/SQLite/dipendenze statiche coincidenti. Nessun benchmark prestazionale in questo gate. Resta aperta la regressione headless ufficiale C4-01C; la distruzione concorrente resta fuori ambito.

## 15 dicembre — C4-01A PASS verificato

- [Evidenza C4-01A](docs/evidence/2026-12-15-restmemory-c4-01a.it.md): 1196/1196 asserzioni, 44 esecuzioni, 22 HeapTrc zero blocchi, 150 benchmark, exit 0; statistiche ricalcolate. Pin FPC/SQLite e binario release C3 storico identici. A 100k C4/C3 mediane appaiate insert -0,084%, sparse -0,287%, dense -0,005%, idle -0,696%, HWM 0%; tutti gli IQR includono zero. Nessuna regressione sistematica osservata, nessuna prova di speedup o equivalenza statistica. C4-01B gate nativo edge/lifecycle PASS; restano regressione headless ufficiale e review lifecycle C4-01C prima di C4-02.

## 15 dicembre — C3 recuperato e C4-01 implementato

- [Evidenza e candidato C4-01](docs/evidence/2026-12-15-restmemory-c4-01-candidate.it.md): recupero originale e pubblicazione fork verificati; checksum C3 remoto identico. Branch framework research/restmemory-c4, candidato `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`. Alla creazione iniziale non erano state eseguite build/test; stato successivamente superato dalle qualificazioni C4-01A e C4-01B. C3 resta congelato.

## Cronologia 15 dicembre — recupero inizialmente bloccato (risolto)

- [Evidenza C4-00](docs/evidence/2026-12-15-restmemory-c4-00-source-recovery.it.md): recuperato da GitHub il commit ufficiale mORMot2 `80bfb37efa3dadca3d91ba789af220b55e46dc87`; verificato il parent `6289463a555345c5dd835e5d193e546c6c55d656`. A quella revisione, `src/orm/mormot.orm.storage.pas` ha Git blob SHA-1 `e68fd81994b651cfa17a28d19fb7f5ee907b70f2` (non è lo SHA-256 richiesto per il file C3).
- Il candidato C3 locale `e2b75fd6530e1cbe865f0d740ac51875595d7bd0` non è stato trovato in `slapshot/mormot2-labs` né in `synopse/mORMot2`; la ricerca commit GitHub non ha restituito risultati. Il precedente inventario della workstation (15 dicembre, 08:43 UTC) lo segnalava assente da tutti i worktree framework esaminati e non rilevava archivi/evidenze RESTMEMORY nelle directory controllate. L'evidenza pubblica C3 riporta lo SHA-256 atteso dell'unità `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e` e lo SHA-256 dell'archivio C3-R1 `dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938`, ma non contiene i byte del sorgente né il diff candidato.
- **Esito gate: PARZIALE / BLOCCATO.** La baseline ufficiale è recuperata; C3 esatto no. Non è possibile verificare il suo SHA-256. Nessuna modifica al sorgente C4, build, test o benchmark. C4-01 e C4-02 restano NON AVVIATI. Non ricostruire C3 dagli estratti del paper e non procedere con il refactoring finché non viene recuperato e verificato l'originale sorgente/oggetto commit o un archivio sorgente esatto.

## 14 dicembre — FULL-R1C PASS

- [Evidenza suite ufficiale verificata](docs/evidence/2026-12-14-restmemory-upstream-01c-full-r1c.it.md): stessi binari, percorsi corti, quattro bind AF_UNIX PASS. Ufficiale 0/211808360 fallimenti, C3 0/211720444; verificata somma dei 21 gruppi per variante, exit 0. Blocker socket risolto. Suite headless disponibile, NTP disabilitato, Oracle saltato, DuckDB server senza asserzioni. Labs estesi, Debian e review lifecycle aperti. Post: tentativi sperimentali e approfondimento internals mORMot2, senza svalutare competenze generali. Il 15 dicembre è stato aperto, su richiesta dell'operatore, uno studio C4 separato prima della pubblicazione; C3 resta congelato e invariato. C4 non ha ancora modifiche sorgente o gate runtime.

## Cronologia 14 dicembre — FULL-R1B e decisione editoriale

Archivio FULL-R1B SHA-256 `666bad79aca282a02f7177a99187b5886a064653681cfb98a18468181a01f1ed`: entrambe le build riuscite, ufficiale 5/211006554 fallimenti, C3 5/211218009, stessa cascata Multi thread process dopo bind socket Unix. Lunghezza percorso ipotesi da verificare con directory corte. SQLite Memory (1600877), Insert failure (15) e Storage track changes (50) superati su entrambe. Nessun PASS completo. Congelare C3. Post FluxBB a partire dal difetto, stralci C1/C2/C3, costi e limiti, PDF completo con grafici. In quel momento l'estrazione di metodi privati era rinviata a DOPO la pubblicazione forum. Questa decisione storica è stata superata il 15 dicembre dall'apertura dello studio C4 separato; C3 resta congelato. Nessuna integrazione prodotto.


## Ripartenza attuale (prevale sulla cronologia sottostante)

- **C4-01B PASS:** [evidenza](docs/evidence/2026-12-15-restmemory-c4-01b.it.md) · [runner](scripts/qualify-restmemory-c4-01b.sh). 1708/1708 asserzioni, 52/52 esecuzioni, 26/26 HeapTrc senza blocchi residui; C3 e C4 superano lo stesso profilo da 427 asserzioni. Runner C4-01C pubblicato, NON ESEGUITO: [protocollo](docs/evidence/2026-12-15-restmemory-c4-01c-plan.it.md) · [runner](scripts/qualify-restmemory-c4-01c.sh). Eseguire regressione headless official/C3/C4 e review finale lifecycle/ownership. Nessun C4-02 prima del PASS C4-01C.
- [Nota tecnica v0.1 in inglese, bozza prepubblicazione](docs/evidence/2026-12-14-restmemory-upstream-01c-technical-note.md): contratto C1, risultati, confronti, pin e checksum. Evidenze grezze private.
- Fix A/B/D upstream nel commit `80bfb37efa3dadca3d91ba789af220b55e46dc87`; C separata. C1 port locale `0b6e475c8411e7528cd336cc32c22faa8b68553d`; sorgenti Labs eseguiti `512f0f37d4a5366a96896b997746f9db0e14fe46`. Questo commit documentale non è una nuova esecuzione.
- R1 bloccato al linking (oggetti statici ignorati da Git); R1B 124 asserzioni, 112 superate e 12 fallimenti attesi, 10 esecuzioni; R3A 270/270, 8 debug; R4A 510/510, 24 esecuzioni; R4B 126/126 workload, 20 coppie misurate per dimensione. Quattro gate completati con exit 0; dettagli e limiti nella nota.
- [C2-R1B evidenza verificata](docs/evidence/2026-12-14-restmemory-upstream-01c-c2-r1b.it.md): R1 preflight fallito conservato; R1B 598/598 asserzioni, 22/22 esecuzioni, 11 HeapTrc senza blocchi residui, 171/171 workload, exit 0. Commit locale `83dcba688640c8632d0f9fa082faab9ed1ce5f8e`. A 100k C2 vs C1: insert +0,080%, sparse −4,805%, dense −0,004%, idle −9,938%, HWM −1,800%. Statistiche ricalcolate.
- [C3-R1 evidenza verificata](docs/evidence/2026-12-14-restmemory-upstream-01c-c3-r1.it.md): 640/640 asserzioni (598 C3 + 21 edge ciascuno C2/C3), 24 esecuzioni, 13 HeapTrc senza blocchi, 300 workload; C3 locale `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`. A 100k idle C3/ufficiale −38,095%, C3/C2 −41,020%, HWM −0,780%. Congelare C3; suite ufficiale headless comparativa PASS (FULL-R1C); Labs estesi e review ancora aperti. Paper con grafici da aggiornare.
- Post Synopse pubblicato secondo l'operatore; addendum preparato, pubblicazione non verificata; PDF non verificato. C2/C3 tentativi sperimentali, nessuna promessa prestazionale o produttiva. Nessun merge dev/main; Insert Failure e Storage Track Changes ufficiali PASS su entrambe; revisione estesa ancora aperta.

---

## Cronologia precedente (12 dicembre, conservata)

# Stato corrente — RESTMEMORY-01G

Aggiornato 12 dicembre 2026 (Europe/Rome) · Branch `feature/lab-restmemory-01` · R7E PASS · prossima preparazione delle segnalazioni upstream.

**Ripartire da questo documento**, leggendo prima [AGENTS.md](AGENTS.md) e la [versione inglese](PROGRESS.md) (contratto operativo completo e pin esatti). [Roadmap](docs/RESTMEMORY.it.md), [Lab 53E](labs/53e-restmemory-tracking/README.it.md), [issue #3](https://github.com/slapshot/mormot2-labs/issues/3). Le evidenze datate sono il registro storico, non duplicarle. Aggiornare entrambi i file PROGRESS dopo ogni gate; non cancellare tentativi falliti.

## Acquisito

- Patch A: MainEngineAdd restituisce ID nonzero dopo INSERT fallito; correzione qualificata [R4](docs/evidence/2026-12-11-restmemory-01g-r4.it.md), [R4B](docs/evidence/2026-12-11-restmemory-01g-r4b.it.md).
- Patch B: ultima cancellazione non persistita; [R5](docs/evidence/2026-12-12-restmemory-01g-r5.it.md), [R5B](docs/evidence/2026-12-12-restmemory-01g-r5b.it.md), [R5C](docs/evidence/2026-12-12-restmemory-01g-r5c.it.md).
- C1: batch immutabile irrisolto, verifica status/risultati per operazione, blocco e risoluzione esplicita con token; nessun replay alla cieca. [R7A](docs/evidence/2026-12-12-restmemory-01g-r7a.it.md), [R7B](docs/evidence/2026-12-12-restmemory-01g-r7b.it.md), [R7C](docs/evidence/2026-12-12-restmemory-01g-r7c.it.md). Contratto sperimentale, non API upstream accettata. RAM non equivale a durabilità.
- D: in EngineUpdate ramo non-unique, modified non inizializzata; FillFrom(SentData,@modified). [R7D4](docs/evidence/2026-12-12-restmemory-01g-r7d4.it.md) 744/744 sui candidati; [R7D5](docs/evidence/2026-12-12-restmemory-01g-r7d5.it.md) formalmente PASS, D isolata 226/226, ABC1D debug 270/270, 17 esecuzioni candidate e 17 HeapTrc senza blocchi non liberati.
- [R7D6](docs/evidence/2026-12-12-restmemory-01g-r7d6.it.md) PASS, 36 processi e oracle SQL. 100k righe ABD→ABC1D: insert 50,434→52,656 ms; sparso 2,557→2,922 ms; massivo 77,593→80,793 ms; idle100 44,356→49,261 ms; HWM 36192→41356 KiB. Incremento mediano per coppia +4,64%, +13,46%, +3,46%, +11,06%, +14,27%. Misure in memoria, non disco o contesa.

## Ripartenza operativa

- Repo slapshot/mormot2-labs, feature/lab-restmemory-01. Sorgenti Labs eseguiti `01584317ba1a21e6f808b25120599ac186b039fb`; hash orchestratori nelle evidenze R7E, codice pubblicato coincidente con gli script archiviati. I commit successivi non sono esecuzioni.
- Framework originale `d3eb95d0cfcc80f25f6093781800564858f46117`, ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`, D isolata `51b04758ad0a174cd8ddcfe9c2e069d54a25eb6f`. Worktree locali, non pin upstream. FPC 3.2.5, SQLite dinamica 3.54.1 alt1, hash e source ID in [PROGRESS.md](PROGRESS.md). Usare il percorso reale dei worktree R7D4 conservati, senza ipotizzare directory.
- **R7E PASS.** [Runner](scripts/qualify-restmemory-r7e.py) e [protocollo ed evidenza finale](docs/evidence/2026-12-12-restmemory-01g-r7e.it.md): 30/30 build, 40/40 esecuzioni, 1370/1370 asserzioni, 40 HeapTrc senza blocchi non liberati, exit 0. Conservati i tentativi precedenti. Prossimo passo: segnalazioni upstream indipendenti.
- [Bozza forum D in inglese](docs/evidence/2026-12-12-restmemory-patch-d-forum-draft.md), basata sull’evidenza D isolata di R7D5. La verifica del sorgente sul master Synopse ha riscontrato la mancanza della maschera di output. Mantenere A, B e D indipendenti. Pubblicazione e risposte sulle bozze A/B restano da verificare. L’invio richiede autorizzazione esplicita.
- C1: approfondire unique/copy, callback reentranti, errori di cattura, produttori multipli, riconfigurazione, distruzione, altri engine. Nessuna garanzia exactly-once o crash durability. Poi riprendere roadmap generale RESTMEMORY (group commit, coda bounded, journal/replay, lifecycle daemon, snapshot atomici, soak, integrazione) e aggiornare volume tecnico/editoriale mediante riferimenti.
- Heartbeat invariato sul pin ufficiale; nessun intervento sul pilot, nessun merge dev/main o cambio dipendenze senza approvazione.

Metodo: specifiche e registro nel repository, test nativi Pascal, Python per orchestrazione/oracoli esterni, log grezzi privati. Conservare errori e limitazioni. Evitare di ricostruire ogni volta una lunga sintesi di chat.


## 15 dicembre — Prima esecuzione C4-01C bloccata durante la build ufficiale

- Tre archivi caricati sono stati verificati tramite checksum: `18dbbeedd4559e5b720ba337ad0d23338e4861e2944c99e1a7b7dd1db03bc2ae` (tentativo completo 16:45:59), `ebe86dfdd2bc43a3ec9d4a2337bfbc837658662dc053e6734886f28162ddeac2` (solo preflight dipendenze 16:46:39) e `70c4238f5cbb3f0843a62f3932a29af99f9e8b248429b9310219abda37f9908b` (tentativo completo 16:46:39). Entrambi i tentativi completi hanno superato preflight, checkout sorgenti e hash C3/C4, poi si sono fermati compilando la revisione ufficiale a `test/mormot2tests.dpr(62,3)`: `Can't find unit mormot.tools.ecc`. Nessun eseguibile di test è stato avviato e non esistono risultati di suite.
- Causa nel runner: l'elenco FPC `-Fu` ometteva `src/tools/ecc` e `src/tools/jop`, benché il DPR di test fissato li referenzi esplicitamente (righe 62–63). Le unità sono presenti nel commit ufficiale. Il runner ora aggiunge entrambe le directory, verifica i due file in ogni checkout, ne registra gli SHA-256 e controlla che siano identici tra official/C3/C4. È una correzione del percorso di build del runner; nessun sorgente framework o commit candidato è stato modificato. Nuovo SHA-256 runner: `af7d075e7b6f0985e1f09cbb6f4f6f4361e665f1d222881fd2c0712d96b7d96c`. Ripetere sequenzialmente tutte e tre le varianti; questi tentativi bloccati non costituiscono un risultato di regressione.
