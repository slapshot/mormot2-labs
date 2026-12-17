# Lab Conteggio dei fallimenti concorrenti (MT04)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64; mORMot2 ufficiale bf51968f4862d197727495dcf264783830fbb0d8, DEBUG/RTL/HeapTrc. Nessuna dipendenza EP01. Campagna negativa dedicata, non registrare nel manifest positivo test-native.sh. TNegativeSuite estende TSynTestsLogged solo per esporre i fallimenti; lab.native.runner invariato. Oracolo esterno Bash verifica exit code, marker e memoria. PASS della campagna significa osservazione valida, non necessariamente comportamento corretto del framework.

1/2/4/8 worker, tre prove ciascuno, 1000 Check e 4 fallimenti univoci per worker. 45000 chiamate, 180 fallimenti. Conteggi indipendenti e confronto esatto degli identificativi; registrazione TestName anche se vuoto. Mancata contabilizzazione o falso PASS sono finding.

Eseguire: `bash scripts/lab54-negative-campaign.sh <checkout-ufficiale>`.
