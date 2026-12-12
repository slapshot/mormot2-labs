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

## Esecuzione — 12 dicembre 2026, 14:27 +01:00 — PASS formale

Archivio finale `RESTMEMORY-01G-R7E-20261212-142702-xkefnsf7.tar.xz`, SHA256 ricalcolato e coincidente `a28d723742087944444ecf8b8a537bb534359ff82beda8b3162a6128bc440932`. Exit gate 0. Entrambi i driver build exit 0; 30/30 compilazioni, 40/40 esecuzioni native, 1370/1370 asserzioni. Verificati i 40 riepiloghi nativi e i 40 report HeapTrc, tutti senza blocchi non liberati. Ordinari ABD e ABC1D 499 ciascuno, probe D 113 ciascuno, C1 146 solo ABC1D. Otto worker indipendenti, runtime seriale, debug O1/g/gl/gh RTL. Compilazione 24,409 + 24,999 = 49,408 s; runtime 2,240 + 2,606 = 4,846 s; totale prima dell'archiviazione 55,331 s. Dodici esecuzioni Lab 53E verificano esplicitamente il source ID SQLite; 28 si basano sul preflight. Sei esecuzioni con riepilogo TSynTests storico non hanno un campo cases_failed indipendente. I blob Git degli orchestratori in ca4125c coincidono con i sorgenti archiviati; il commit successivo non è quello eseguito. Hash e pin esatti nella [versione inglese](2026-12-12-restmemory-01g-r7e.md).

### Storico tentativi

Verificati tutti e sei gli SHA256 rispetto ai file di controllo. Nomi archivi con prefisso RESTMEMORY-01G-R7E-20261212- e suffisso .tar.xz. Log grezzi privati.

| Archive suffix | Exit | SHA256 | Esito |
|---|---:|---|---|
| 140937-bcxsqesp | 2 | `56a5959858592d94e197da62102bd439472b584023a0837503af3b6549615322` | Solo preflight |
| 141552-bq_jcjdc | 1 | `e5d4f0ad5b32cb17d8d79775d8becd8e4efce30dd8760d8894ce6fee6395b1e3` | Provenienza build incompleta; name shadowing Python |
| 141913-984czdam | 1 | `63ac317506fcae0b5dfd9bcedde9a70a3f21a68ed579dc6e5a7b409e8552e1f2` | Controllo processi interrotto dopo build; identità PID non accertata |
| 142147-292zmi40 | 1 | `581271b111bda786e148afadc301c5a6a94223762f0ff9b61f732c8e1b8c6d1c` | 38/40 accettate; riepilogo storico Lab 12 respinto |
| 142315-jwthxdh3 | 1 | `5c8c452ef323e174922bac9f5445300f65cc63ce3e3ae125b9a1866df0cf33ed` | 38/40 accettate; stesso problema riepilogo storico |
| 142702-xkefnsf7 | 0 | `a28d723742087944444ecf8b8a537bb534359ff82beda8b3162a6128bc440932` | 40/40 PASS |

Isolamento best-effort; controllo processi ristretto alle invocazioni di script, senza prova che il vecchio PID fosse un falso positivo. Correzioni dell'orchestrazione Python e del riepilogo storico Lab 12, nessuna modifica a framework o test Pascal. Nessuna qualifica produttiva, durabilità su disco o SLA. Prossimo passo: segnalazioni indipendenti A/B/D, C1 discussione API separata. Nessun invio upstream senza approvazione.
