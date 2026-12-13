# Metodo HTTP-BASE-01

[English](HTTP-BASE-01.md) · [Qualifica](../evidence/2026-12-13-http-base-01.it.md)

Il Lab 13 possiede il controller e la composizione del server loopback. Il controller gestisce routing e politica delle risposte, il presenter serializza i DTO pubblici e il reader sintetico fornisce dati deterministici attraverso la sua interfaccia. Il server arresta i worker prima di rilasciare il controller. I client Pascal e TypeScript del Lab 14 verificano in modo indipendente lo stesso contratto. I Lab 15 e 16 condividono un solo runner esterno e, per ogni allocatore, lo stesso eseguibile Lab 13.

## Verifica dei sorgenti

Il checkout ufficiale locale era pulito alla revisione `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`. Il costruttore async applica le quattro opzioni sperimentali così.

| CLI | Flag upstream | Comportamento nella revisione |
|---|---|---|
| `intern` | `hsoHeadersInterning` | Alloca una tabella di interning e la assegna al contesto HTTP. |
| `smooth` | `hsoThreadSmooting` | Favorisce i worker di polling già attivi e ne risveglia altri secondo necessità. Il ramo del costruttore esclude l'affinità per CPU e socket. |
| `affinity` | `hsoThreadCpuAffinity` | Tenta di assegnare listener async e worker del pool a singole CPU logiche. Il runner campiona le maschere effettive dei thread. |
| `nostats` | `hsoNoStats` | Disattiva gli incrementi in `THttpServerSocketGeneric.IncStat`. Il conteggio esterno resta il riferimento. |

[Definizione delle opzioni](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.server.pas#L495-L546) · [Costruttore async](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L8463-L8508) · [Risveglio dei worker](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L5683-L5791) · [Assegnazione delle CPU](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.threads.pas#L4472-L4487) · [Incremento condizionale](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.server.pas#L3444-L3450)

Con `FPC_X64MM`, `mormot.uses.inc` inserisce per prima la unit `mormot.core.fpcx64mm` e disattiva `FPC_LIBCMM`. La unit usa di default `FPCMM_SERVER` e installa l'allocatore nell'inizializzazione. Entrambe le build release usano `-O2`. La variante nativa aggiunge `-dFPC_X64MM`. Il runner verifica l'entry point e l'inizializzatore nella mappa di link, registra il comando del compilatore e calcola l'hash del binario che esegue. Il debug RTL conserva `-O1 -g -gl -gh`. Il reader della fixture HTTP è sintetico e in memoria, quindi il source ID SQLite è N/A per le misure HTTP.

[Include mORMot](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/mormot.uses.inc#L9-L28) · [Default dell'allocatore](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.fpcx64mm.pas#L55-L78) · [Inizializzazione](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.fpcx64mm.pas#L4236-L4260)

## Contratto di misura

- Il runner avvia un nuovo server su una porta effimera di `127.0.0.1`, attende il suo READY, lo arresta via stdin e, alla scadenza, lo termina e lo attende. Il lock è condiviso con il runner di build parallela. Eseguire altri test e compilazioni fuori dalla finestra di misura.
- Ogni processo Python usa una connessione persistente HTTP/1.1 e attende la risposta prima di inviare la richiesta successiva. Il carico usa `GET /api/v1/assets/edge-01/health`. Le probe prima e dopo verificano anche `/api/v1/health`. Per ogni risposta misurata il runner richiede stato 200 e corrispondenza byte per byte con il corpo asset verificato.
- Lo screening usa 5 s di warm-up e 10 s di misura. Per laboratorio e allocatore ripete tre volte la baseline e il candidato più veloce dello screening, con 5 s di warm-up e 20 s di misura. La baseline usa due worker sync nel Lab 15 e quattro worker async nel Lab 16, secondo le CPU disponibili. L'ordine della coppia si alterna. Lo smoke usa 1 s per fase. Le due fasi aprono connessioni distinte.
- Il runner contabilizza ogni tentativo misurato come successo, stato errato, corpo errato, errore di connessione, scrittura, lettura o timeout. I percentili usano il rango più vicino sulle sole risposte riuscite. Il throughput divide le risposte corrette per il tempo misurato lato client. CPU 100% equivale a una CPU logica. I picchi RSS e thread sono campionati via procfs. HWM è il massimo riportato dal kernel durante la vita del processo e comprende il warm-up.
- Il recupero ripristina i confronti storici di trasporto, worker, RTL e allocatore nativo, oltre alle singole opzioni async. Le campagne storiche usavano `wrk`, più livelli di connessione e sottoprofili degli allocatori. Questa campagna usa un client Python a ciclo chiuso sullo stesso host del server. CPU del client, scheduling, kernel e cache condivise limitano l'attribuzione a una singola opzione o all'allocatore.

[Specifica operativa](../../labs/15-http-benchmark/SPEC.md) · [Confronto Lab 16](../../labs/16-http-options/SPEC.md)
