# R7A — candidato sperimentale Patch C1 (NON ESEGUITO)

[Versione inglese, contratto e limiti](2026-12-12-restmemory-01g-r7a.md).

Confronto A+B contro A+B+C1: A elimina il falso ID positivo, B la cancellazione finale. C1 conserva un batch serializzato e gli esiti attesi; verifica status, conteggio e valori dei risultati; azzera lo stato catturato solo dopo serializzazione completa, invia copia separata e blocca altri invii su esito irrisolto. Nuove mutazioni restano dirty. API sperimentale con token per tentativo: AllApplied=True dopo verifica/riconciliazione completa; False solo dopo verifica che nulla è stato applicato, autorizza un singolo retry al flush successivo. Nessuna deduzione automatica da status, nessun replay indiscriminato. Stato solo RAM.

Due build parallele, controlli ordinari e A/B per variante; c1-blocked atteso 14/21 baseline, 21/21 candidato; c1-resolve solo candidato 33/33 atteso. Nessuna esecuzione ancora. Nessun aggiornamento Heartbeat o invio upstream. Limiti: autorizzazione/cache durante enqueue, reentrancy, eccezioni, concorrenza reale, distruzione con batch irrisolto, costi e altri engine ancora da qualificare. I vecchi test R6 rimangono invariati come caratterizzazione, non diventano test di replay automatico del nuovo contratto.

## Risultato runtime verificato — 12 dicembre 2026

SHA256 verificato `948595c5b41c849240f09d5da8c47de48ec0d55facadebb253f108deb531e3ad`. Labs `f472143bc0de424e3cf235dbe84f06884fc88538`, AB `37b28c0a2f88a062ae572f0d40a5e4ce1740cf91`, ABC1 `09a975734603a54ec7379bd2933c5eb38db562f0`. FPC 3.2.5; SQLite 3.54.1 alt1, 37 source ID corrispondenti. Diff limitato a mormot.orm.storage.pas. Gate exit 0; 17/17 esiti attesi e heap trace senza blocchi non liberati. Due build parallele 10 s wall, compilatore 10,0/9,6 s; runtime 1 s alla risoluzione intera. AB 103/110, ABC1 143/143: 253 asserzioni, sette fallimenti attesi in AB. Blocco 14/21 -> 21/21; risoluzione 33/33 (14,10,9). Conservata mutazione successiva a fallimento; concorrenza durante invio ancora da qualificare con R7B. Nessuna garanzia a crash, nessun cambio al prodotto.
