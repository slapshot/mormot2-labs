# Lab Contratti negativi del runner (54F)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; mORMot2 ufficiale bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. Nessuna dipendenza EP01. Campagna negativa dedicata, non registrare nel manifest positivo test-native.sh. TNegativeSuite estende TSynTestsLogged solo per esporre i fallimenti; lab.native.runner invariato. Oracolo esterno Bash verifica exit code, marker e memoria. PASS della campagna significa osservazione valida, non necessariamente comportamento corretto del framework.

Nove modalità isolate: positivo, Check(false), eccezione nel corpo, zero check, eccezione MethodSetup, eccezione MethodCleanUp, filtro senza corrispondenze, timeout pool con rilascio/join e watchdog esterno. Contatori lifecycle reali. Watchdog exit 124; nessuna garanzia HeapTrc su terminazione forzata.

Eseguire: `bash scripts/lab54-negative-campaign.sh <checkout-ufficiale>`.
