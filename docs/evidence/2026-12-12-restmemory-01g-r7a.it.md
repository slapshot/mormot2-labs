# R7A — candidato sperimentale Patch C1 (NON ESEGUITO)

[Versione inglese, contratto e limiti](2026-12-12-restmemory-01g-r7a.md).

Confronto A+B contro A+B+C1: A elimina il falso ID positivo, B la cancellazione finale. C1 conserva un batch serializzato e gli esiti attesi; verifica status, conteggio e valori dei risultati; azzera lo stato catturato solo dopo serializzazione completa, invia copia separata e blocca altri invii su esito irrisolto. Nuove mutazioni restano dirty. API sperimentale con token per tentativo: AllApplied=True dopo verifica/riconciliazione completa; False solo dopo verifica che nulla è stato applicato, autorizza un singolo retry al flush successivo. Nessuna deduzione automatica da status, nessun replay indiscriminato. Stato solo RAM.

Due build parallele, controlli ordinari e A/B per variante; c1-blocked atteso 14/21 baseline, 21/21 candidato; c1-resolve solo candidato 33/33 atteso. Nessuna esecuzione ancora. Nessun aggiornamento Heartbeat o invio upstream. Limiti: autorizzazione/cache durante enqueue, reentrancy, eccezioni, concorrenza reale, distruzione con batch irrisolto, costi e altri engine ancora da qualificare. I vecchi test R6 rimangono invariati come caratterizzazione, non diventano test di replay automatico del nuovo contratto.
