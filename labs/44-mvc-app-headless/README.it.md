# Lab 44 — MVC-App e isolamento headless

Qualificazione nativa e desktop riferita PASS il 9 dicembre 2026; [evidenze upstream](../../docs/evidence/2026-12-09-upstream.it.md). Eseguibile separato che riusa le unit domain, contracts e application della [MVC control room](../mvc-control-room/README.it.md), senza duplicare il core e senza database, listener HTTP o adapter MVC. Il programma browser esistente resta invariato. Il servizio in memoria non dimostra sostituibilità della persistenza durevole.

Bulka depreca esplicitamente MGM a favore di [MVC-App](https://abulka.github.io/patterns/mvca-pattern/). Nella variante server il Service Layer esistente svolge il ruolo Application, mentre TMvcApplicationRest è Controller/ViewModel di presentazione. Non occorre un ulteriore strato di inoltro. Controller e caller headless condividono ILabControlRoom; le risposte sono snapshot, non BO mutabili. [HexMVC](https://abulka.github.io/patterns/hexmvc/) e [Ports & Adapters](https://alistair.cockburn.us/hexagonal-architecture/) motivano porte di persistenza ai confini reali.

Fonti storiche alla revisione esaminata: [IMvcApplication / TMvcApplication](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/core/mormot.core.mvc.pas#L737-L798), [TMvcApplicationRest / runner](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/src/rest/mormot.rest.mvc.pas#L40-L251). RestModel e helper ORM non sono necessari al controller; opzioni di pubblicazione esplicite, auth/CSRF/scope/cache da qualificare in produzione.

## Gate

```bash
bash scripts/build-labs.sh 44-mvc-app-headless
build/labs/44-mvc-app-headless/44-mvc-app-headless
```

Il build usa una directory unit pulita e rifiuta unit compilate MVC/actions del lab e MVC/REST/ORM/DB di mORMot. Non è un analizzatore statico generale. Test nativi: due riferimenti allo stesso servizio, comando/query, lifetime, snapshot disaccoppiati, rifiuto e no-op idempotente. Rieseguire a parte regressioni native e HTTP della control room. Incremento futuro: porta persistenza con parità memoria/SQLite, guasti transazionali, eventi tipizzati post-commit, unsubscribe e concorrenza. Nessun nuovo risultato misurato.

[English](README.md)

## Estensione desktop LCL

[Due eseguibili Lazarus, locale e remoto](desktop/README.it.md), candidati; build separata e smoke bidirezionale.

## Aggiornamento qualificazione — 07/12/2026

Gate completato secondo il report operatore: test nativi headless e MVC, build desktop e guard dipendenze, test wire WebSocket indipendente multi-client e risottoscrizione (1 test, 0,330 s). Rimane un ResourceWarning Python relativo al cleanup HTTPError nell'oracolo. Smoke GUI manuale: il client Lazarus remoto si aggiorna automaticamente e immediatamente; il browser richiede ancora refresh manuale per visualizzare le modifiche. Aggiornamento automatico browser: difetto noto non bloccante, rinviato a bassa priorità, [issue #2](https://github.com/slapshot/mormot2-labs/issues/2). Causa non accertata; cache, upgrade WebSocket e gestione JavaScript sono ipotesi da verificare. Obiettivo architetturale e push desktop accettati per il lab; gate GUI completo multi-client, reconnect e lifecycle non dichiarati PASS. Nessun workaround con polling. Persistenza reale non qualificata.

## Qualificazione DEV in negozio — 14/12/2026

Gate eseguito dall'operatore sul branch `dev`, HEAD `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`, con FPC 3.2.5, Lazarus 4.8/LCL Qt6 isolata e mORMot2 pinned a `ead6470c0c4abba78c11ca8bc157e5cfee804972`: build desktop-local e desktop-remote con dependency guard PASS; build e test nativi headless PASS; build server MVC e suite nativa PASS (12 assert, zero fallimenti, HeapTrc zero blocchi Pascal pendenti); test wire indipendente WebSocket broadcast/risottoscrizione PASS (1 test, 0,323 s). Il gate shell completo termina con `NEGOZIO DEV QUALIFICATION PASS`; il log non è stato allegato, quindi i dettagli diagnostici del compilatore sono rappresentati dal riepilogo terminale dell'operatore. Python emette il noto `ResourceWarning` per un `HTTPError 400` non chiuso nell'helper wire; il test passa. Questa evidenza qualifica build e test automatici sulla seconda postazione, non un nuovo smoke grafico né la qualifica completa dello shutdown Qt. Eseguire smoke grafico locale/remoto e registrare separatamente exit code e HeapTrc. Resta aperto il follow-up browser [issue #2](https://github.com/slapshot/mormot2-labs/issues/2).
