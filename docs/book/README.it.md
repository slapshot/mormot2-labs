# Progettare software con Free Pascal e mORMot2

## Architettura, Object Pascal e sistemi ad alte prestazioni

Progetto editoriale indipendente e non ufficiale. Non è un catalogo di API: parte da problemi di ingegneria, propone alternative, spiega meccanismi e contratti, e verifica le proprietà con esperimenti riproducibili.

[English](README.md) · [Capitolo campione](it/04-01-collections-and-ownership.md)

## Indice ragionato (provvisorio)

### I. Fondamenti di ingegneria del software

Object Pascal, contratti, ownership, SOLID, GRASP, composizione e architettura modulare. Laboratori di riferimento: 01, 07, 10, unit-boundaries.

### II. Modello di dominio e applicazione

Aggregati, DTO, inversione delle dipendenze, adapter e test double. Laboratori di riferimento: 02, 11, 12, extensibility-contracts.

### III. Persistenza

ORM, identità, confini transazionali, coerenza, backup e Unit of Work. Laboratori di riferimento: 03–05, 23–23F, 24B, 38, 39.

### IV. Algoritmi, memoria e prestazioni

Collezioni, hashing, ricerca, ordinamento, code con priorità, località cache, allocatori e misure. Laboratori di riferimento: 08, 21, 22, 24, 30–32, 41–52.

### V. Comunicazione e web nativo

HTTP, REST, SOA, MVC, Mustache, client indipendenti e streaming. Laboratori di riferimento: 06, 09, 13–17, 25, 26, MVC labs, 34, 36.

### VI. Concorrenza e affidabilità

Thread pool, code limitate, timer, backpressure, retry e recovery. [Caso di studio: compilazione parallela](it/06-01-parallel-builds.md). Laboratori di riferimento: 18–20, 23C, 23C2, 37, 47–48.

### VII. Sicurezza e operatività

Autenticazione, crittografia, TLS, logging, metriche e lifecycle. Laboratori di riferimento: 27–29C, 32, 33, 40.

### VIII. Integrare i componenti

Servizio di monitoraggio fittizio; architettura, verifica indipendente e trade-off di deployment. Laboratori di riferimento: New synthetic case study; not a private product.

## Stato editoriale

Sono pubblici il capitolo campione e il [caso di studio sulla compilazione parallela](it/06-01-parallel-builds.md); l'indice indica argomenti programmati, non capitoli già scritti. Il manoscritto integrale non è distribuito qui. La versione editoriale, le licenze del testo e del codice e l'eventuale pubblicazione commerciale richiedono decisione esplicita. Non riprodurre materiale di libri o documentazione altrui senza diritto.

Metodo: problema, invarianti, architettura, sorgenti e revisione registrata, prova positiva/negativa, misura, limiti, esercizi e riferimenti. Nessun log grezzo o dato di infrastruttura privata. Le misure del libro devono riferirsi al commit realmente verificato, non alla semplice importazione del sorgente.

Gli esercizi correnti utilizzano checkout ufficiale mORMot2 pulito e SQLite dinamico; registrare le revisioni effettive anziché imporre il vecchio pin. Le evidenze storiche conservano la toolchain originale.

## Ricerca avanzata (pianificata)

[HTTP-BASE-01](../../labs/15-http-benchmark/SPEC.md) recupera i benchmark dei Lab 15/16 prima di [SCALE-01/02](../research/SCALE-00.md). Temi futuri: tuning HTTP, allocatori, scalabilità verticale, load balancing, replica ORM, consistenza e durabilità. Nessun risultato ancora misurato; il volume avanzato è un possibile progetto editoriale separato, non un libro pubblicato. Mantenere distinti i fondamenti.
