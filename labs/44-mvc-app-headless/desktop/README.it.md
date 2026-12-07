# Lazarus/LCL — isolamento desktop, estensione Lab 44

Candidato, NON ESEGUITO. Due eseguibili LCL condividono la stessa form e il contratto ILabControlRoom. Il desktop locale inietta il servizio originale in memoria; il remoto inietta un proxy HTTP nativo mORMot2 (THttpClientSocket) con parser JSON FPC. Il remoto non deve compilare dominio o servizio concreto. Nessuno importa MVC server o ORM. Core e server web esistenti invariati.

Due asset, liveness, health, revisione, pulsanti Healthy/Unhealthy e Refresh esplicito. Nessun polling né push dichiarato. I/O sincrono ammesso soltanto per prototipo loopback (timeout socket 1500 ms, non deadline end-to-end verificata); in produzione worker bounded e aggiornamento sul main thread. In caso di esito incerto rileggere prima di ripetere. API didattica senza auth/TLS: mai esporre fuori loopback.

## Lazarus e mORMot2

Usare checkout pinned già disponibile, FPC 3.2.5, Lazarus/LCL (target 4.8). Verificare lazbuild --help e il widgetset installato (gtk2 o qt6). Nessuna installazione automatica. Il package ufficiale [mormot2.lpk](https://github.com/synopse/mORMot2/blob/ead6470c0c4abba78c11ca8bc157e5cfee804972/packages/lazarus/mormot2.lpk) si apre e compila via Package > Open Package File; aggiungere la dipendenza al progetto se desiderato. Il lab usa invece i percorsi espliciti del pin; non mescolare PPU di compilatori o revisioni diverse. Form costruita da codice senza risorsa LFM.

```bash
export LCL_WIDGETSET=gtk2
# MORMOT_DIR e FPC_BIN come per gli altri lab
bash scripts/build-desktop.sh
```

Aprire build/desktop/desktop-local/desktop-local.lpi oppure build/desktop/desktop-remote/desktop-remote.lpi nell'IDE. Build desktop opt-in, non modifica build-all o registry nativo.

## Smoke

1. Senza server web, avviare build/desktop/desktop-local/desktop-local. Router e API Healthy, revisione 1. Router Unhealthy: revisione 2, liveness e API invariati. Ripetere: revisione 2. Riaprire: nuova memoria, revisione 1.
2. Compilare bash scripts/build-labs.sh mvc-control-room. In un terminale separato avviare build/labs/mvc-control-room/mvc-control-room 8098 labs/mvc-control-room/views labs/mvc-control-room/public. Lasciare stdin aperto. Browser: http://127.0.0.1:8098/labroom/ui/default.
3. Avviare build/desktop/desktop-remote/desktop-remote 8098. Modificare router dal desktop e rileggere browser; modificare API dal browser e premere Refresh desktop. Confrontare salute e revisione. Ripetere un comando idempotente. Fermare server, Refresh: dati non disponibili e mutazioni disabilitate; riavviare e Refresh: stato fresco.
4. Verificare gate dipendenze, Lab 44 nativo e regressioni web. Registrare pin, compilatore, versione LCL/widgetset e osservazioni. La prova riguarda il vertical slice sintetico, non persistenza o sicurezza di produzione.

[English](README.md)
