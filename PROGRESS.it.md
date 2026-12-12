# Stato corrente — RESTMEMORY-01G

Aggiornato 12 dicembre 2026 (Europe/Rome) · Branch `feature/lab-restmemory-01` · R7D6 PASS · R7E implementato, preflight verificato, gate completo NON ESEGUITO.

**Ripartire da questo documento**, leggendo prima [AGENTS.md](AGENTS.md) e la [versione inglese](PROGRESS.md) (contratto operativo completo e pin esatti). [Roadmap](docs/RESTMEMORY.it.md), [Lab 53E](labs/53e-restmemory-tracking/README.it.md), [issue #3](https://github.com/slapshot/mormot2-labs/issues/3). Le evidenze datate sono il registro storico, non duplicarle. Aggiornare entrambi i file PROGRESS dopo ogni gate; non cancellare tentativi falliti.

## Acquisito

- Patch A: MainEngineAdd restituisce ID nonzero dopo INSERT fallito; correzione qualificata [R4](docs/evidence/2026-12-11-restmemory-01g-r4.it.md), [R4B](docs/evidence/2026-12-11-restmemory-01g-r4b.it.md).
- Patch B: ultima cancellazione non persistita; [R5](docs/evidence/2026-12-12-restmemory-01g-r5.it.md), [R5B](docs/evidence/2026-12-12-restmemory-01g-r5b.it.md), [R5C](docs/evidence/2026-12-12-restmemory-01g-r5c.it.md).
- C1: batch immutabile irrisolto, verifica status/risultati per operazione, blocco e risoluzione esplicita con token; nessun replay alla cieca. [R7A](docs/evidence/2026-12-12-restmemory-01g-r7a.it.md), [R7B](docs/evidence/2026-12-12-restmemory-01g-r7b.it.md), [R7C](docs/evidence/2026-12-12-restmemory-01g-r7c.it.md). Contratto sperimentale, non API upstream accettata. RAM non equivale a durabilità.
- D: in EngineUpdate ramo non-unique, modified non inizializzata; FillFrom(SentData,@modified). [R7D4](docs/evidence/2026-12-12-restmemory-01g-r7d4.it.md) 744/744 sui candidati; [R7D5](docs/evidence/2026-12-12-restmemory-01g-r7d5.it.md) formalmente PASS, D isolata 226/226, ABC1D debug 270/270, 17 esecuzioni candidate e 17 HeapTrc senza blocchi non liberati.
- [R7D6](docs/evidence/2026-12-12-restmemory-01g-r7d6.it.md) PASS, 36 processi e oracle SQL. 100k righe ABD→ABC1D: insert 50,434→52,656 ms; sparso 2,557→2,922 ms; massivo 77,593→80,793 ms; idle100 44,356→49,261 ms; HWM 36192→41356 KiB. Incremento mediano per coppia +4,64%, +13,46%, +3,46%, +11,06%, +14,27%. Misure in memoria, non disco o contesa.

## Ripartenza operativa

- Repo slapshot/mormot2-labs, feature/lab-restmemory-01. Ultimo Labs eseguito `152a4f9c3dc726a5da04e064de21a21fa2542a80`; i commit documentali successivi non sono esecuzioni.
- Framework originale `d3eb95d0cfcc80f25f6093781800564858f46117`, ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`, D isolata `51b04758ad0a174cd8ddcfe9c2e069d54a25eb6f`. Worktree locali, non pin upstream. FPC 3.2.5, SQLite dinamica 3.54.1 alt1, hash e source ID in [PROGRESS.md](PROGRESS.md). Usare il percorso reale dei worktree R7D4 conservati, senza ipotizzare directory.
- **R7E.** [Runner](scripts/qualify-restmemory-r7e.py) e [protocollo con esito del preflight](docs/evidence/2026-12-12-restmemory-01g-r7e.it.md). Revisioni ABD/ABC1D e provenienza FPC/SQLite verificate. Attese 499 asserzioni nelle 15 suite per variante, più 113 D per variante e 146 C1 in ABC1D. Verificata separatamente la creazione di due worktree Labs detached e puliti. Compilazione ed esecuzione restano in attesa di conferma della disponibilità della workstation. Quando libera, usare otto worker debug isolati e runtime seriale.
- [Bozza forum D in inglese](docs/evidence/2026-12-12-restmemory-patch-d-forum-draft.md), basata sull’evidenza D isolata di R7D5. La verifica del sorgente sul master Synopse ha riscontrato la mancanza della maschera di output. Mantenere A, B e D indipendenti. Pubblicazione e risposte sulle bozze A/B restano da verificare. L’invio richiede autorizzazione esplicita.
- C1: approfondire unique/copy, callback reentranti, errori di cattura, produttori multipli, riconfigurazione, distruzione, altri engine. Nessuna garanzia exactly-once o crash durability. Poi riprendere roadmap generale RESTMEMORY (group commit, coda bounded, journal/replay, lifecycle daemon, snapshot atomici, soak, integrazione) e aggiornare volume tecnico/editoriale mediante riferimenti.
- Heartbeat invariato sul pin ufficiale; nessun intervento sul pilot, nessun merge dev/main o cambio dipendenze senza approvazione.

Metodo: specifiche e registro nel repository, test nativi Pascal, Python per orchestrazione/oracoli esterni, log grezzi privati. Conservare errori e limitazioni. Evitare di ricostruire ogni volta una lunga sintesi di chat.
