# R7B — Mutazioni concorrenti e rifiuti ripetuti C1 (NON ESEGUITO)

[Contratto e provenienza](2026-12-12-restmemory-01g-r7b.md).

Riutilizzo del candidato R7A esatto, nessuna modifica al framework. TThread esegue flush, due TEvent fermano l'invio prima di SQL con watchdog 10 s. Il thread principale tenta un secondo flush, modifica di nuovo il record catturato, aggiunge e cancella record. Verifica SQL dopo join, sia invio riuscito sia rifiutato, retry autorizzato nel secondo caso, poi nuove mutazioni. Caso separato rifiuti ripetuti: payload immutato, token nuovo, rifiuto token obsoleto e nessun reinvio automatico. Attesi 58/58 nuovi controlli (17+24+17), oltre 65 precedenti, una build. Non ancora stress multi-producer, errori di cattura, reentrancy o durabilità. Nessun invio upstream.
