# Lazarus/LCL — isolamento desktop, estensione Lab 44

Build/link riusciti secondo il report dell'operatore del 07/12/2026 su Linux x86_64, FPC 3.2.5, Lazarus 4.8 e Qt6; smoke funzionale iniziale riportato sotto; gate completo e controllo dipendenze ancora aperti. Due eseguibili LCL condividono la stessa form e il contratto ILabControlRoom. Il desktop locale inietta il servizio originale in memoria; il remoto inietta un proxy HTTP nativo mORMot2 (THttpClientSocket) con parser JSON FPC. Il remoto non deve compilare dominio o servizio concreto. Nessuno importa MVC server o ORM. Core e server web esistenti invariati.

Due asset, liveness, health, revisione, pulsanti Healthy/Unhealthy e Refresh esplicito. Nessun polling né push dichiarato. I/O sincrono ammesso soltanto per prototipo loopback (timeout socket 1500 ms, non deadline end-to-end verificata); in produzione worker bounded e aggiornamento sul main thread. In caso di esito incerto rileggere prima di ripetere. API didattica senza auth/TLS: mai esporre fuori loopback.

## Lazarus e mORMot2

Usare checkout ufficiale pulito, FPC 3.2.5, Lazarus/LCL (target 4.8). Verificare lazbuild --help e il widgetset installato (gtk2 o qt6). Nessuna installazione automatica. Il package ufficiale [mormot2.lpk](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/packages/lazarus/mormot2.lpk) si apre e compila via Package > Open Package File; aggiungere la dipendenza al progetto se desiderato. Il lab usa invece i percorsi espliciti del checkout selezionato; non mescolare PPU di compilatori o revisioni diverse. Form costruita da codice senza risorsa LFM.

```bash
export LCL_WIDGETSET=qt6
# MORMOT_DIR e FPC_BIN come per gli altri lab
bash scripts/build-desktop.sh
```

Aprire build/desktop/desktop-local/desktop-local.lpi oppure build/desktop/desktop-remote/desktop-remote.lpi nell'IDE. Build desktop opt-in, non modifica build-all o registry nativo.

## Smoke

1. Senza server web, avviare build/desktop/desktop-local/desktop-local. Router e API Healthy, revisione 1. Router Unhealthy: revisione 2, liveness e API invariati. Ripetere: revisione 2. Riaprire: nuova memoria, revisione 1.
2. Compilare bash scripts/build-labs.sh mvc-control-room. In un terminale separato avviare build/labs/mvc-control-room/mvc-control-room 8098 labs/mvc-control-room/views labs/mvc-control-room/public. Lasciare stdin aperto. Browser: http://127.0.0.1:8098/labroom/ui/default.
3. Avviare build/desktop/desktop-remote/desktop-remote 8098. Modificare router dal desktop e rileggere browser; modificare API dal browser e premere Refresh desktop. Confrontare salute e revisione. Ripetere un comando idempotente. Fermare server, Refresh: dati non disponibili e mutazioni disabilitate; riavviare e Refresh: stato fresco.
4. Verificare gate dipendenze, Lab 44 nativo e regressioni web. Registrare revisione, compilatore, versione LCL/widgetset e osservazioni. La prova riguarda il vertical slice sintetico, non persistenza o sicurezza di produzione.

[English](README.md)

## Riproduzione della toolchain Qt6 su un'altra postazione

Le PPU LCL della distribuzione erano incompatibili con la RTL del compilatore FPC 3.2.5 personalizzato (checksum system differente). Soluzione: copia scrivibile dei sorgenti Lazarus 4.8 in area utente, configurazione primaria separata e ricompilazione ricorsiva. GTK2 non completava il linking per assenza di gdk-x11-2.0 e gtk-x11-2.0; Qt6 e Qt6Pas erano disponibili. Verificare librerie e sorgenti sulla nuova postazione; non trasferire PPU tra macchine e non modificare Lazarus di sistema. Entrambi gli eseguibili hanno completato il linking con comandi lazbuild espliciti; per il remoto 254505 righe, 6,5 secondi, 56 warning, 819 hint, 80 note. Evidenza riportata dall'operatore, non audit warning né qualifica runtime. Lo script espone ora le opzioni equivalenti, ma il wrapper aggiornato non è ancora stato eseguito.

```bash
# Select a user-owned copy of the Lazarus 4.8 source tree, not system PPUs.
export FPC_BIN=/usr/local/bin/fpc
export LCL_WIDGETSET=qt6
export LAZARUS_DIR=/path/to/lazarus-4.8-fpc325
export LAZARUS_PCP="$LAZARUS_DIR/config-fpc325-qt6"
export LCL_REBUILD=1
mkdir -p build/evidence/LAB44-DESKTOP
bash -o pipefail -c 'bash scripts/build-desktop.sh 2>&1 | tee build/evidence/LAB44-DESKTOP/build-qt6.log'
```

## Evidenza manuale — 07/12/2026

Smoke funzionale riportato dall'operatore: entrambi gli eseguibili LCL Qt6 linkati; form locale avviata senza server web e snapshot iniziale revisione 1; server MVC esistente con snapshot JSON revisione 4; interazione del desktop remoto e visibilità delle modifiche nel browser dopo refresh manuale confermate. Obiettivo architetturale dimostrato per il vertical slice sintetico, senza modifiche al core. Push non implementato. Gate completo aperto: evidenze esplicite per no-op, direzione inversa, riconnessione, guard dipendenze e regressioni native ancora da raccogliere. Shutdown locale Qt6/Wayland: EAccessViolation nonostante zero blocchi Pascal pendenti da HeapTrc; causa non identificata; successiva evidenza shutdown remoto XCB sotto. Doppio bind sulla porta 8098: EAsyncConnections seguito da EAccessViolation durante cleanup e quattro blocchi pendenti segnalati; regressione distinta da indagare, non perdita del core dimostrata. Non dichiarare PASS del gate completo. Candidato successivo: notifica applicativa tipizzata dopo mutazione riuscita, invalidazione/revisione fuori dal lock del core, adapter WebSocket/SSE per browser e eventuale sottoscrizione desktop, snapshot autorevole al reconnect. No polling, nessuna dipendenza GUI nel BOM. Persistenza reale non ancora verificata.

## Follow-up shutdown — 07/12/2026

Output fornito dall'operatore: `QT_QPA_PLATFORM=xcb ./build/desktop/desktop-remote/desktop-remote 8098` ritorna al prompt senza EAccessViolation riportata. HeapTrc: 23.581 blocchi allocati e 23.581 liberati (1.347.687/1.421.000 byte), zero blocchi pendenti, heap size/free heap 229.376 byte. Shutdown osservato riuscito del client remoto con Qt6 XCB (X11, tramite XWayland in sessione Wayland), non prova del backend Wayland nativo. L'operatore riferisce anche assenza di AV con Qt Wayland, ma il log fornito seleziona esplicitamente XCB: tenere distinto il resoconto sul backend nativo dall'evidenza del comando. XCB è il fallback funzionante osservato. L'AV precedente del client locale non è ancora risolta da questa prova su un eseguibile diverso: ripetere shutdown locale/remoto con entrambi i backend e acquisire exit code prima di chiudere la regressione lifecycle. HeapTrc copre le allocazioni gestite da Pascal, non tutte quelle native Qt.

## Push event-driven (candidato, NON ESEGUITO)

Il Service Layer riceve la porta opzionale IControlRoomEvents; emette TControlRoomChanged solo dopo una mutazione reale e dopo il rilascio del lock. No-op e rifiuti non pubblicano. La consegna è best-effort, non durevole; l'errore del subscriber non annulla lo stato. Adapter TControlRoomPush: protocollo WebSocket standard control-room.v1 su /labroom/events, stessa porta HTTP, broadcast di JSON {type: control-room.changed, revision: N}. Nessun protocollo SOA aggiuntivo; browser e desktop rilegono il DTO autorevole all'evento e al reconnect. Browser single-flight; LCL callback via Application.QueueAsyncCall con coalescing e rimozione callback al destroy, timer solo per riconnessione. Il client desktop locale mantiene la propria istanza indipendente. La notifica non garantisce consegna in presenza di backpressure/guasti: mantenere Refresh manuale. I/O HTTP e handshake desktop ancora sincroni, solo lab loopback. Per produzione: worker, autenticazione, tenant scope, limiti e garanzia resync su perdita di eventi. Test nativi aggiunti per mutazione/no-op/rifiuto/subscriber guasto. Smoke: due browser + due desktop remoti, modifica da ognuno, convergenza senza Refresh; arresto/riavvio server, resync, chiusura, gate dipendenze. Non dichiarare PASS prima di esecuzione.

## Aggiornamento qualificazione — 07/12/2026

Gate completato secondo il report operatore: test nativi headless e MVC, build desktop e guard dipendenze, test wire WebSocket indipendente multi-client e risottoscrizione (1 test, 0,330 s). Rimane un ResourceWarning Python relativo al cleanup HTTPError nell'oracolo. Smoke GUI manuale: il client Lazarus remoto si aggiorna automaticamente e immediatamente; il browser richiede ancora refresh manuale per visualizzare le modifiche. Aggiornamento automatico browser: difetto noto non bloccante, rinviato a bassa priorità, [issue #2](https://github.com/slapshot/mormot2-labs/issues/2). Causa non accertata; cache, upgrade WebSocket e gestione JavaScript sono ipotesi da verificare. Obiettivo architetturale e push desktop accettati per il lab; gate GUI completo multi-client, reconnect e lifecycle non dichiarati PASS. Nessun workaround con polling. Persistenza reale non qualificata.

## Qualificazione seconda postazione — 07/12/2026

Evidenza riportata dall'operatore in negozio (Arch/Omarchy x86_64): FPC 3.2.5 in /usr/local/bin/fpc (symlink a /opt/fpc-fixes32/bin/fpc), lazarus e lazarus-qt6 4.8-1, qt6-base 6.12.0-5, qt6-wayland 6.12.0-1, qt6pas 6.2.10-4, mORMot2 in detached HEAD al pin ead6470c0c4abba78c11ca8bc157e5cfee804972. Pacchetti e sorgenti LCL già presenti. Riprodotta la copia utente indipendente di Lazarus e la ricompilazione ricorsiva LCL Qt6 tramite il wrapper desktop. Il comando di qualificazione ha raggiunto NEGOZIO QUALIFICATION PASS: build desktop e guard dipendenze, build/test nativo headless, build/test nativo MVC (12 assert, zero fail, zero blocchi Pascal pendenti da HeapTrc riportato), test wire WebSocket indipendente broadcast/risottoscrizione (1 test, 0,325 s, OK). Rimane il ResourceWarning Python HTTPError noto. Percorso evidenza configurato: build/evidence/LAB44-DESKTOP-NEGOZIO/gate.log (log integrale non allegato qui). Smoke grafico e shutdown sulla seconda postazione ancora non riportati; issue browser #2 aperta. Nessuna qualifica lifecycle completa o assenza di leak nativi Qt dichiarata.

## Qualifica upstream — 09/12/2026

[Evidenze](../../../docs/evidence/2026-12-09-upstream.it.md): build e guard dipendenze dei due desktop, suite native MVC/headless e wire broadcast/resubscribe PASS (1 test, 0,329 s). L'operatore riferisce propagazione browser senza refresh; causa originaria non isolata. Accettazione multi-client/reconnect/shutdown completa e seconda postazione ancora aperte. Le osservazioni sopra sono storiche. Il desktop non richiede SQLite; usare checkout ufficiale, LAB_MORMOT_SHA opzionale e toolchain Lazarus/Qt6 selezionata.

## Qualificazione DEV in negozio — 14/12/2026

Gate eseguito dall'operatore sul branch `dev`, HEAD `9178951da9eccbfe674479a3c8c4e9c20d1ac4ab`, con FPC 3.2.5, Lazarus 4.8/LCL Qt6 isolata e mORMot2 pinned a `ead6470c0c4abba78c11ca8bc157e5cfee804972`: build desktop-local e desktop-remote con dependency guard PASS; build e test nativi headless PASS; build server MVC e suite nativa PASS (12 assert, zero fallimenti, HeapTrc zero blocchi Pascal pendenti); test wire indipendente WebSocket broadcast/risottoscrizione PASS (1 test, 0,323 s). Il gate shell completo termina con `NEGOZIO DEV QUALIFICATION PASS`; il log non è stato allegato, quindi i dettagli diagnostici del compilatore sono rappresentati dal riepilogo terminale dell'operatore. Python emette il noto `ResourceWarning` per un `HTTPError 400` non chiuso nell'helper wire; il test passa. Questa evidenza qualifica build e test automatici sulla seconda postazione, non un nuovo smoke grafico né la qualifica completa dello shutdown Qt. Eseguire smoke grafico locale/remoto e registrare separatamente exit code e HeapTrc. Resta aperto il follow-up browser [issue #2](https://github.com/slapshot/mormot2-labs/issues/2).
