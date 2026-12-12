# RESTMEMORY-01G-R7E — protocollo di regressione debug estesa

R7E confronta ABD `276b2de765ceab2963494304eb76318c7d8dd7a0` e ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`, con D in entrambi. Due worktree Labs detached usano lo stesso commit di `feature/lab-restmemory-01`. Un clone locale privato possiede i metadati Git dei worktree. I worktree del framework sono sorgenti di compilazione. [Selezione R5B](2026-12-12-restmemory-01g-r5b.it.md) · [Preflight e D indipendente R7D5](2026-12-12-restmemory-01g-r7d5.it.md) · [Coppia esatta R7D6](2026-12-12-restmemory-01g-r7d6.it.md).

Passare la directory esistente che contiene `mormot2-abd` e `mormot2-abc1d`. Il preflight verifica revisioni e parent, pulizia dei sorgenti, SHA256 del launcher FPC 3.2.5 e del compilatore x86_64, source ID e SHA256 della libreria dinamica SQLite 3.54.1 alt1. Il runner registra il commit Labs e gli hash degli script di orchestrazione. Il solo preflight produce un archivio e restituisce codice gate 2.

```sh
python3 scripts/qualify-restmemory-r7e.py --preflight-only "$R7D4_DIR"
```

Eseguire il gate completo quando la workstation è libera da altre compilazioni e benchmark per tutta la durata del gate. Il controllo locale copre i processi visibili. Una sandbox può vedere soltanto il proprio namespace PID. Dal branch Labs, usare la stessa directory e confermare la disponibilità della workstation al lancio.

```sh
python3 scripts/qualify-restmemory-r7e.py --host-idle-confirmed "$R7D4_DIR"
```

Il runner compila 15 lab per variante con otto worker, directory di compilazione private, output `-FU` e `-FE` separati, `-O1 -g -gl -gh` e allocatore RTL. I binari nativi vengono eseguiti in serie, in directory private nuove con fixture sintetiche. Ogni esecuzione verifica l’hash della copia del binario prima e dopo l’avvio. Lab 53E riscontra a runtime versione e source ID SQLite. Le altre suite ereditano l’ambiente del loader dinamico verificato nel preflight. Il gate richiede conteggi esatti, conferma nativa di successo, zero asserzioni e casi falliti, zero blocchi non liberati, corrispondenza degli hash ed exit zero. L’archivio privato include log di compilazione e runtime, exit, hash, matrici previste e osservate, tempi delle fasi e SHA256 del tar.xz. I tempi riguardano il gate debug.

| Suite registrate | Asserzioni per variante, nell’ordine indicato |
|---|---|
| 03, 05, 12 | 3, 8, 11 |
| 23, 23B2, 23C, 23C2 | 21, 18, 12, 21 |
| 23D, 23E, 23F | 27, 11, 8 |
| 53A, 53B, 53C, 53D, 53E | 14, 13, 302, 19, 11 |
| **Totale, 15 suite per variante** | **499** |

| Probe | Varianti | Asserzioni |
|---|---|---:|
| D | ABD e ABC1D | 113 ciascuna (`mask-diagnostic` 84, `mask-direct` 12, `engine-mask` 17) |
| C1 | ABC1D | 146 (`c1-blocked` 21, `c1-resolve` 33, `c1-concurrent` 58, `c1-capture` 34) |
| **Totale, 40 esecuzioni** | **30 ordinarie, 6 D, 4 C1** | **1.370** |

Il [protocollo inglese](2026-12-12-restmemory-01g-r7e.md) riporta i conteggi derivati dai singoli casi Pascal. `issue3-failure` e `retry-mixed` restano riproduzioni storiche del contratto di ripetizione automatica. Con C1, `AllApplied=False` richiede la verifica esterna dell’assenza di effetti, `True` richiede la verifica completa o la riconciliazione. Uno status negativo o parziale lascia incerto l’esito.

Per Synopse, mantenere indipendenti le riproduzioni A, B e D. R7E confronta i candidati combinati. Discutere C1 come API separata e trattare le questioni aperte su copie con campi unique e cronologia dirty, callback rientranti, riconfigurazione con lavoro pendente, eccezioni di cattura oltre i casi iniettati, molti produttori, distruzione con batch irrisolto, attendibilità dei risultati di altri engine e costo in memoria. I batch irrisolti sono mantenuti in RAM. [A](2026-12-11-restmemory-01g-r4.it.md) · [B](2026-12-12-restmemory-01g-r5.it.md) · [Bozza D in inglese](2026-12-12-restmemory-patch-d-forum-draft.md).

## Preflight sulla workstation — 12 dicembre 2026, 14:09 +01:00

**Gate completo NON ESEGUITO.** Il preflight di 0,384 s ha verificato Labs `01584317ba1a21e6f808b25120599ac186b039fb`, le revisioni candidate e il toolchain sopra indicati. Un controllo separato ha creato entrambi i worktree Labs detached e puliti al commit indicato. I conteggi previsti sono stati riscontrati con i log R5B e R7D5 conservati. Il parser ha respinto riepiloghi mancanti, duplicati e incoerenti usando il testo dei log conservati. Tempi di compilazione e runtime, asserzioni eseguite e risultati HeapTrc restano da misurare.

Archivio privato di preflight `RESTMEMORY-01G-R7E-20261212-140937-bcxsqesp.tar.xz`, SHA256 verificato `56a5959858592d94e197da62102bd439472b584023a0837503af3b6549615322`, exit gate 2. L’elenco dei processi della sandbox non consente di verificare lo stato dell’altra sessione sulla workstation. Conferma della disponibilità della workstation in attesa.
