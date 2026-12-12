# R7C — Qualificazione cattura incompleta (NON ESEGUITO)

[Contratto inglese](2026-12-12-restmemory-01g-r7c.md).

Riutilizzo ABC1 esatto R7A/R7B, senza modifica framework. Override nativo RecordCanBeUpdated su oeUpdate: rifiuto False oppure eccezione iniettata, dopo accodamento Delete e Add. Verifica nessun invio, nessuno snapshot incompleto pubblicato, stato SQL originale. Rimosso il fault senza nuove mutazioni, la ricattura deve inviare tutte e tre le operazioni, con ID e payload SQL esatti. Due casi da 17 asserzioni, oltre ai 123 controlli R7B: 157 asserzioni attese in cinque esecuzioni, una build. Non qualifica tutti gli errori di allocazione, callback/reentrancy o assenza generale di deadlock. Nessuna garanzia prestazionale o a crash. Da eseguire.

## Risultato runtime verificato — 12 dicembre 2026

SHA256 verificato `46e7dcc8e88784a63c76f87dcf86294e77e1299e029c9c6c4c529abcc5b6059d`. Labs `2b3a0dfc845040b952b63f40e91c2e3cd197eaa2`, ABC1 09a97573, FPC 3.2.5, SQLite 3.54.1 alt1, source ID e hash corrispondenti. Gate exit 0, 157/157 asserzioni e cinque esecuzioni PASS, cinque heap trace senza blocchi non liberati. Build 436458 righe, 9,5 s compilatore, 10 s wall. Cattura rifiutata 17/17, eccezione durante enqueue 17/17, 2,77 ms complessivi. Nessun invio parziale e nessuna perdita nei due casi provati. Nessun cambio framework. Reentrancy, allocazioni, durabilità e regressione estesa ancora aperte.
