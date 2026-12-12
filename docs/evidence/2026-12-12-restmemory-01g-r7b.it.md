# R7B — Mutazioni concorrenti e rifiuti ripetuti C1 (NON ESEGUITO)

[Contratto e provenienza](2026-12-12-restmemory-01g-r7b.md).

Riutilizzo del candidato R7A esatto, nessuna modifica al framework. TThread esegue flush, due TEvent fermano l'invio prima di SQL con watchdog 10 s. Il thread principale tenta un secondo flush, modifica di nuovo il record catturato, aggiunge e cancella record. Verifica SQL dopo join, sia invio riuscito sia rifiutato, retry autorizzato nel secondo caso, poi nuove mutazioni. Caso separato rifiuti ripetuti: payload immutato, token nuovo, rifiuto token obsoleto e nessun reinvio automatico. Attesi 58/58 nuovi controlli (17+24+17), oltre 65 precedenti, una build. Non ancora stress multi-producer, errori di cattura, reentrancy o durabilità. Nessun invio upstream.

## Risultato runtime verificato — 12 dicembre 2026

SHA256 verificato `17ad31506e02ed69bc64148eb46892331fa5f38e94d71d17a901264a36f01542`. Labs `48ce698cc87c00eb9a089b0d1663c5b5d364558c`, ABC1 `09a975734603a54ec7379bd2933c5eb38db562f0`, FPC 3.2.5, SQLite 3.54.1 alt1, undici source ID corrispondenti. Gate exit 0: 123/123 asserzioni, quattro esecuzioni PASS, quattro heap trace senza blocchi non liberati. Build 436363 righe, 9,5 s compilatore, 10 s wall. Ordinario 11/11; blocco 21/21; risoluzione 33/33; concorrenza 58/58 (17 invio riuscito, 24 rifiutato, 17 retry ripetuto), 205,95 ms complessivi per la suite concorrente. Entrambe le prove concorrenti terminano con due record SQL esatti. Nessun timeout, flush sovrapposto rifiutato, mutazioni successive conservate. Non è benchmark di throughput, né stress multi-producer. Nessun cambio framework o invio upstream.
