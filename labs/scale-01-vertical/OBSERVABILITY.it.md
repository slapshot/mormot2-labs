# SCALE-01D1 — Baseline di osservabilità

Stato: CANDIDATO / NON ESEGUITO. Nessuna modifica alle garanzie ACK, alla persistenza, ai lock, ai limiti del batch o al polling da 1 ms. [Contratto completo](OBSERVABILITY.md).

I contatori per run espongono watermark DURABLE, esiti di attesa (confermato, fallito, timeout), somma e massimo delle durate monotone delle attese e delle transazioni, batch massimo. Le durate di append/applicazione sono registrate solo al completamento del batch; non misurano il singolo fsync. ASYNC non attende e non usa la seconda transazione. Il timeout non dimostra perdita o rollback. Nessun nuovo lock, aggiornamenti nel gate esistente. Costo della strumentazione ancora da misurare.

Eseguire `python3 scripts/qualify-scale-01.py --profile observability`: tre build, regressioni native, HeapTrc, wire base e prove funzionali OFF/ASYNC/DURABLE su fixture separate, verifica indipendente HTTP/SQLite e contatori dopo drain. Campioni procfs e snapshot archiviati con SHA256. Avvio fino a readiness comprende anche inizializzazione fixture; non è il tempo isolato di replay. Non è una misura di capacità. D2 screening, D3 sincronizzazione, D4 workload, D5 qualifica isolata restano aperti.


Esecuzione verificata: [evidenza D1](../../docs/evidence/2026-12-13-scale-01d1.it.md). PASS funzionale locale, capacità NON ESEGUITA.
