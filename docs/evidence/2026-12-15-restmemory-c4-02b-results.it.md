# RESTMEMORY-C4-02B — Risultati qualificati

**Decisione: PASS per il candidato nativo tracking/flush.** Il candidato framework resta isolato: nessun merge, proposta upstream o integrazione prodotto è stata eseguita.

## Revisioni ed evidenze

- Baseline framework: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07` (`research/restmemory-c4`).
- Candidato framework: `4057ba7ec219c60e0e183d0115647e35c4698cb1` (`research/restmemory-c4-02b`); un solo commit avanti rispetto alla baseline, modifica soltanto `src/orm/mormot.orm.storage.pas` (+5 righe, nessuna rimozione).
- Sorgente benchmark Labs: `05858a54e9f58eb3ce92b327a66bb7d2e0046190`.
- Revisione runner: `9372e557717b30d47290924a600aa537e2ed7dc5`.
- Archivio completo: `RESTMEMORY-C4-02B-20261215-180512-VScstuqh.tar.xz`; SHA-256 `34b5105c2c7b05bfcc2cb369216ba1ccc3df96db3a85c382090aa65d85c16c32`; exit del gate `0`.
- Snapshot del runner effettivamente eseguito: SHA-256 `efbc2fe9455161e261a874f8aa72f1636f36bb780e820b6298b0587a15732c43`.
- Bundle audit sanitizzato committato con questo report: `RESTMEMORY-C4-02B-audit.tar.xz`; SHA-256 `d1a746c2d10efc2f09ed1dd08d906838e812c7d34d6f6471e86037211ed8f775`. Contiene snapshot del runner, provenienza sanitizzata, risultati native, tutti i 150 campioni benchmark, TSV completo e marcatore di exit.

## Ambiente e integrità del gate

Omarchy Linux x86_64; AMD Ryzen 9 6900HX (16 CPU logiche); governor performance; FPC 3.2.5; memory manager RTL; SQLite dinamica 3.54.1, source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Hash di compilatore, SQLite e dipendenze statiche nel bundle audit.

- Exit 0; nessun marcatore STOP, ERROR o FAIL.
- 52 esecuzioni probe native (13 probe × baseline/candidato × debug/benchmark); 1.708/1.708 asserzioni superate.
- 26 report HeapTrc debug: zero blocchi non liberati.
- 150 processi benchmark: baseline/candidato × 1k/10k/100k × 25 ripetizioni.
- 24 coppie abbinate misurate per cardinalità più un warmup per variante/cardinalità (72 coppie misurate complessive).
- Sei permutazioni bilanciate first/middle/last; ordine sparse head/tail alternato.
- Tutti i 150 log contengono lo SQLite source ID fissato e un record ciascuno di `FLUSH_BENCH`, `FLUSH_POSITION_BENCH` e `FLUSH_ORDER`. Nessun campione mancante o malformato. Gli oracoli SQL verificano cardinalità e payload esatti e assenza di transazioni attive dopo le fasi misurate.

## Risultati prestazionali paired

Le percentuali sono variazioni mediane paired del candidato rispetto alla baseline C4; negativo significa più veloce. IQR è l'intervallo inclusivo Q1–Q3 delle variazioni percentuali paired. Tempi in microsecondi; RSS in KiB. Il bundle audit contiene tutte le 27 metriche e i campioni completi.

| Righe | Metrica | Mediana baseline | Mediana candidato | Variazione mediana paired | IQR paired | Coppie più veloci |
|---:|---|---:|---:|---:|---:|---:|
| 1k | singolo middle | 13,00 | 12,00 | -8,013% | -15,575% a 0,000% | 16/24 |
| 1k | singolo last | 13,00 | 10,00 | -18,182% | -27,597% a -5,494% | 19/24 |
| 1k | sparse tail 1% | 33,00 | 32,00 | -8,333% | -21,250% a 0,000% | 17/24 |
| 10k | singolo middle | 60,00 | 77,00 | -21,820% | -29,042% a +6,189% | 16/24 |
| 10k | singolo last | 72,50 | 50,00 | -39,984% | -57,403% a -21,380% | 21/24 |
| 10k | sparse tail 1% | 172,00 | 132,50 | -21,251% | -31,556% a -7,418% | 19/24 |
| 100k | singolo first | 1.626,50 | 1.617,00 | -0,718% | -10,628% a +8,387% | 14/24 |
| 100k | singolo middle | 1.602,00 | 989,50 | -38,571% | -44,295% a -26,534% | 24/24 |
| 100k | singolo last | 1.634,50 | 746,00 | -53,392% | -58,560% a -46,688% | 24/24 |
| 100k | sparse tail 1% | 2.490,00 | 1.506,50 | -40,279% | -46,291% a -35,477% | 24/24 |
| 100k | dense 100% | 78.523,00 | 78.161,50 | -0,427% | -2,135% a +0,411% | 16/24 |
| 100k | insert | 53.202,50 | 52.985,00 | -0,254% | -1,202% a +1,571% | 12/24 |
| 100k | peak RSS | 41.000 | 41.054 | +0,029% | -0,156% a +0,449% | 10/24 |

## Interpretazione

A 100k righe, flush middle, last e sparse-tail migliorano in tutte le 24 coppie: rispettivamente 38,6%, 53,4% e 40,3% di variazione mediana paired. A 10k last e sparse-tail mostrano la stessa direzione; a 1k l'effetto è più contenuto.

First-dirty, dense e insert sono sostanzialmente neutri a 100k. Anche peak RSS è neutro a 100k (+0,029%). A 10k peak RSS aumenta dell'1,186% (160 KiB), risultando maggiore in 23/24 coppie: la piccola differenza specifica per dimensione viene registrata. Il risultato dei 100 flush idle a 100k è +4,303%, ma l'IQR va da -2,625% a +10,446%: è inconcludente e va monitorato, non attribuito alla modifica dei puntatori.

## Decisione e perimetro

C4-02B soddisfa i criteri di correttezza native e prestazionali paired per questa ottimizzazione tracking/flush. Il candidato resta sul branch framework isolato. Nessun merge nella baseline, push a `synopse/mORMot2`, pull request o integrazione prodotto. Durabilità della persistenza, crash recovery, lifecycle concorrente e integrazione prodotto restano attività separate.
