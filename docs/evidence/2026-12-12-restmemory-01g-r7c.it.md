# R7C — Qualificazione cattura incompleta (NON ESEGUITO)

[Contratto inglese](2026-12-12-restmemory-01g-r7c.md).

Riutilizzo ABC1 esatto R7A/R7B, senza modifica framework. Override nativo RecordCanBeUpdated su oeUpdate: rifiuto False oppure eccezione iniettata, dopo accodamento Delete e Add. Verifica nessun invio, nessuno snapshot incompleto pubblicato, stato SQL originale. Rimosso il fault senza nuove mutazioni, la ricattura deve inviare tutte e tre le operazioni, con ID e payload SQL esatti. Due casi da 17 asserzioni, oltre ai 123 controlli R7B: 157 asserzioni attese in cinque esecuzioni, una build. Non qualifica tutti gli errori di allocazione, callback/reentrancy o assenza generale di deadlock. Nessuna garanzia prestazionale o a crash. Da eseguire.
