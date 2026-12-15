# RESTMEMORY-C4-01B — Candidato test nativi edge/lifecycle

15 dicembre 2026. **Implementato, NON ESEGUITO.** [Evidenza inglese e pin](2026-12-15-restmemory-c4-01b.md).

Runner storico C3-R1 recuperato dall'operatore, SHA-256 `fc1705447d27b0f557f268da8c25849d8d418464d24b767ed86c06b9b885c32d`. Archivio storico non recuperato; identità con il runner archiviato non verificabile. Probe storico da 21 asserzioni conservato in Lab 53E. I tre hash delle dipendenze statiche coincidono con C4-01A.

C3/C4-01 congelati, sorgenti Labs `594d6a380ba9034102ed0a6c87d2528f112b4c0b`. [Runner C4-01B](../../scripts/qualify-restmemory-c4-01b.sh), SHA-256 `bb7b8b72d078d0b9e958d90141b43fcbe1b3949d9b6a939437fd41dc14fbbdb7`. Opzione `--preflight-only` verifica le dipendenze locali senza clone o build. Esecuzione completa: checkout isolati da GitHub; non servono worktree, binari dei test o archivi privati di casa. Restano necessari toolchain FPC, SQLite e tre oggetti statici locali con hash esatti; non sono vendorizzati. Sintassi Bash/Python verificata; compilazione Pascal e test non eseguiti.

Attese 4 build, 52 esecuzioni, 1708 asserzioni (299+21+107 per profilo/variante), 26 report HeapTrc. Test dirty first/middle/last, consecutivi, sparsi, densi; ordine batch misti; callback rientranti, riconfigurazione, eccezioni invio e recovery. Un timeout è un fallimento reale. Non si presume che la rientranza sia supportata in ogni scenario; nessuna distruzione concorrente di un oggetto vivo. Gate limitato ai test nativi: regressioni ufficiali, review lifecycle residua e misure lock/write-cost restano aperte. Nessuna ottimizzazione, modifica framework o merge.
