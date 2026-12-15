# RESTMEMORY-C4-02A — Risultati e revisione

**Stato: completato; exit del gate archivio 0.** È una caratterizzazione C3/C4, non una qualificazione di ottimizzazione.

## Provenienza

- Archivio: `RESTMEMORY-C4-02A-20261215-174359-Eb0aXK04.tar.xz`
- SHA-256: `05b756b8cad76a3c8a851664e8ccc33bab80911c73476f9ba5f21fe19365be66` (verificato contro il file checksum caricato)
- C3: `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4-01: `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`
- Labs: `39243222fb25c2fa785464f9932f0e8cae311d0b`
- FPC 3.2.5, memory manager RTL, SQLite dinamica con source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`.
- Host: Ryzen 9 6900HX, 16 CPU logiche; governor CPU riportato come `performance`.

## Integrità dell'esecuzione

- 150 processi benchmark: C3/C4 × 1k/10k/100k × 25 esecuzioni.
- 24 coppie abbinate misurate per cardinalità, più un warmup per variante/cardinalità.
- Tutti i 150 log contengono esattamente un record `FLUSH_BENCH`, uno `FLUSH_POSITION_BENCH` e lo SQLite source ID fissato.
- Nessun campione mancante o malformato; `gate-exit.txt` nell'archivio è `0`.
- Ogni fase misurata ha eseguito predicate SQLite su cardinalità e payload esatti e ha verificato che non restasse una transazione attiva.

## C4 vs C3 — variazione mediana paired a 100k righe

Valore negativo significa C4 più veloce.

| Metrica | Variazione mediana paired | IQR paired | Coppie C4 più lento |
|---|---:|---:|---:|
| Insert | +0,493% | -0,412% a +1,096% | 16/24 |
| Sparse head 1% | -0,041% | -4,586% a +6,640% | 11/24 |
| Dense 100% | +1,173% | +0,760% a +2,039% | 20/24 |
| Singolo first | +3,512% | -5,577% a +16,023% | 15/24 |
| Singolo middle | -5,072% | -16,197% a +14,631% | 10/24 |
| Singolo last | -1,569% | -31,892% a +10,123% | 12/24 |
| Sparse tail 1% | -2,256% | -10,281% a +9,262% | 10/24 |
| 100 flush idle | -0,583% | -10,397% a +7,790% | 11/24 |
| Peak RSS | -0,117% | -0,272% a +0,168% | 9/24 |

C4-01 è un'estrazione strutturale di capture/send/completion. Non modifica traversal o confini dei lock. Non c'è un guadagno prestazionale generale. Il dense 100k mostra in questa esecuzione un piccolo overhead C4 coerente nella direzione; va mantenuto visibile nelle revisioni successive senza sovrainterpretarlo.

## Limite metodologico

Le fasi first/middle/last sono sempre state eseguite in quest'ordine e sparse head precedeva sempre sparse tail. Le differenze assolute sono confuse da cache warming e ordine delle fasi. Sono soltanto descrittive e non dimostrano che la posizione dirty sia la causa della differenza.

La revisione statica del sorgente fornisce un'ipotesi di ottimizzazione indipendente e valida: il prefisso pulito viene individuato sotto `StorageLock`; il pass Add parte da `firstDirty`, ma i pass Update parziale e clear ripartono dall'indice zero. Il prefisso resta pulito fino al rilascio del lock.

## Decisione

C4-02A è completato. Non dedurre uno speedup posizionale dai tempi delle fasi ordinate. È stato creato un piccolo candidato isolato che riutilizza il prefisso già verificato pulito per i cicli Update e clear. Vedi [candidato e piano di qualificazione C4-02B](2026-12-15-restmemory-c4-02b-prefix-reuse.it.md).
