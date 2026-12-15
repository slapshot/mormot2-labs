# RESTMEMORY-C4-01B — Confronto nativo edge e lifecycle

**Esito: PASS (gate nativo circoscritto), 15 dicembre 2026.** Non chiude ancora l'intera fase C4-01: prima di C4-02 restano la regressione headless ufficiale e la review lifecycle.

## Integrità evidenze

- Archivio grezzo conservato localmente e non pubblicato; le regole del repository mantengono privati report grezzi e metadati host.
- SHA-256: `07e43003ae30045650f01e6c7dddd8cd29f21337ae42ce61a51a2ff6a74fc541`; ricalcolato e confrontato con il checksum fornito.
- Runner archiviato SHA-256: `bb7b8b72d078d0b9e958d90141b43fcbe1b3949d9b6a939437fd41dc14fbbdb7`, identico byte per byte al runner C4-01B pubblicato.
- Exit code: 0.
- Archivio: runner, log gate, provenance, results.tsv, quattro log build, 52 log test e 26 log HeapTrc.

## Revisioni esatte

| Componente | Revisione |
|---|---|
| Framework C3 | `e2b75fd6530e1cbe865f0d740ac51875595d7bd0` |
| Framework C4-01 | `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07` |
| Labs/sorgenti test | `594d6a380ba9034102ed0a6c87d2528f112b4c0b` |
| SHA-256 unità storage C3 | `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e` |
| SHA-256 unità storage C4 | `54d597d724997b931d936f3e9a94451f44fd74fbdda0160344a899ac27a3df94` |

Il runner ha usato worktree detached isolati, verificando commit C3/C4 e checkout framework/Labs puliti. C3 è rimasto invariato.

## Toolchain e host

Omarchy Linux, AMD Ryzen 9 6900HX (16 CPU logiche), FPC 3.2.5. Tutti gli hash dei pin coincidono:
- Launcher FPC `1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b`
- ppcx64 `cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13`
- SQLite dinamica 3.54.1 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`
- `sha512-x64sse4.o` `4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592`
- `crc32c64.o` `62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3`
- `libdeflatepas.a` `195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5`

Tutte le quattro build (C3/C4 × profilo debug/benchmark) sono riuscite senza errori del compilatore; ognuna riporta 73 warning e 110 note. I conteggi coincidono, non implica identità del testo diagnostico. Il profilo benchmark è stato usato solo per test funzionali ottimizzati: **C4-01B non contiene benchmark prestazionali né confronti temporali.**

## Gate nativo

52 esecuzioni: 13 probe per variante/profilo, ciascuno eseguito in debug e profilo benchmark ottimizzato. Ogni gruppo ha superato 427/427 asserzioni.

| Probe | Asserzioni per esecuzione | C3 | C4 |
|---|---:|---:|---:|
| Tracking ordinario | 11 | PASS | PASS |
| Mask diagnostica | 84 | PASS | PASS |
| Mask diretta | 12 | PASS | PASS |
| Engine mask | 17 | PASS | PASS |
| Batch bloccato | 21 | PASS | PASS |
| Risoluzione esplicita | 33 | PASS | PASS |
| Flush concorrente | 58 | PASS | PASS |
| Rifiuto/eccezione capture | 34 | PASS | PASS |
| Acknowledgement perso | 6 | PASS | PASS |
| Delete vuoto | 17 | PASS | PASS |
| Delete logger | 6 | PASS | PASS |
| Probe edge storico C3-R1 | 21 | PASS | PASS |
| Nuovi probe edge/lifecycle C4 | 107 | PASS | PASS |
| **Totale per profilo/variante** | **427** | **PASS** | **PASS** |

Totale: **1.708/1.708 asserzioni**, zero casi falliti e exit code zero in tutti i 52 processi. Tutti i **26/26 log HeapTrc debug** riportano zero blocchi non liberati.

Il runner C3-R1 recuperato contiene il probe originale da 21 asserzioni `CleanTailAppendDelete`. L'archivio storico non è stato recuperato, quindi non si dichiara identità byte per byte con la copia archiviata. Il sorgente del probe è conservato in Lab 53E ed è ora eseguito sia contro C3 sia contro C4.

Le nuove 107 asserzioni coprono:
- Dirty in prima, media e ultima posizione; insiemi consecutivi, sparsi e densi (fixture da 65 righe).
- Due Delete, due Add e due Update nello stesso batch, con verifica dell'ordine dei risultati e dello stato SQL esatto.
- Callback sincrone rientranti durante capture e send: nessun flush annidato, snapshot in-flight non esposto/risolvibile, riconfigurazione rifiutata durante il flush e consentita dopo.
- Eccezione di invio iniettata prima dell'applicazione SQL: nessun effetto SQL, snapshot irrisolto conservato, riconfigurazione e retry cieco rifiutati, replay consentito solo con `Resolve(generation, false)`, verifica dello stato SQL finale.

Il test dell'eccezione simula una non-applicazione verificata, non un acknowledgement remoto ambiguo. I probe esistenti di acknowledgement perso e risoluzione restano inclusi nel confronto.

## Decisione e lavoro residuo

C4-01B **PASS**. Il candidato strutturale C4 supera la stessa suite nativa circoscritta di C3, incluso il probe edge storico recuperato e i nuovi casi lifecycle. Durante questo gate non è stato modificato il framework.

La fase C4-01 non è ancora chiusa:
1. Eseguire la suite headless ufficiale mORMot2 disponibile sulle revisioni ufficiale/C3/C4 esatte, con ambiente fissato e confronto risultati.
2. Completare una review mirata di finalizzazione snapshot, confini dei lock, ownership degli oggetti e regole lifecycle supportate; mantenere esplicitamente fuori ambito la distruzione concorrente non supportata.
3. Tenere separato il lavoro prestazionale. Nessuna ottimizzazione C4-02 prima della chiusura C4-01C (regressione ufficiale e review lifecycle).

Nessun push upstream Synopse, integrazione prodotto, merge dev/main o merge del branch framework.
