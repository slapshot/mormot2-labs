# Lab 54H6 — Contesto del task schedulato (MT06)

CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64. Fixture negativa intenzionale.

Il primo metodo schedula due worker (background forzato e pool) e ritorna lasciandoli bloccati su una barriera. Il secondo metodo li rilascia e attende, poi registra il proprio fallimento e schedula due nuovi worker. Attesi cinque fallimenti univoci; per i profili atomici 12 assertion totali.

Con context/reporting i fallimenti tardivi devono essere attribuiti ad AFirstSchedule e quelli nuovi e del chiamante a BReleaseAndReuse. Official/atomic caratterizzano l'attribuzione originale mancante dei worker. Il pool può scegliere thread diversi: gli ID registrati non garantiscono riuso del medesimo thread. Non qualifica tutte le code, timeout, scheduling annidato o teardown.

Eseguire scripts/lab54-mt-patch-qualification.sh con profilo e checkout corrispondenti. Non registrare nel manifest positivo. Nessuna modifica produttiva.
