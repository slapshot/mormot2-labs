# Lab Propagazione delle eccezioni dei worker (MT05)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; mORMot2 ufficiale bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. Nessuna dipendenza EP01. Campagna negativa dedicata, non registrare nel manifest positivo test-native.sh. TNegativeSuite estende TSynTestsLogged solo per esporre i fallimenti; lab.native.runner invariato. Oracolo esterno Bash verifica exit code, marker e memoria. PASS della campagna significa osservazione valida, non necessariamente comportamento corretto del framework.

Sette modalità isolate: raise inline/forced/pool, caught forced/pool, Check(false) forced/pool. Marker di ingresso/finally, controlli con aggregazione dal chiamante, exit code e record di fallimento. Eccezioni non riportate con exit 0 sono finding.

Eseguire: `bash scripts/lab54-negative-campaign.sh <checkout-ufficiale>`.
