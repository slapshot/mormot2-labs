# RESTMEMORY-C4-03 — risultati unificati a sei varianti

**Stato: eseguito; gate native e headless ufficiale PASS; tempi verificati indipendentemente; difetto di reporting RSS individuato e corretto dai campioni grezzi.** Nessuna integrazione in produzione o upstream.

## Provenienza
- Evidence archive: RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3.tar.xz; SHA-256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7; gate exit 0.
- Executed campaign revision: 3d4c77b2d4aaca7b53c3d142e848d960bf1fff9d; executed runner SHA-256 d16bc573f2bc8b8d13be97260ab2b7a181a6510b84fb779370cc9696cb8a638c; original summarizer SHA-256 ce9987631fce7da094dd3832b97244aa96480b5530fcb2e989bd7cabac86d5ff.
- Framework: official 80bfb37efa3dadca3d91ba789af220b55e46dc87; C1 0b6e475c8411e7528cd336cc32c22faa8b68553d; C2 83dcba688640c8632d0f9fa082faab9ed1ce5f8e; C3 e2b75fd6530e1cbe865f0d740ac51875595d7bd0; C4-01 724ad6d540561ebf7f5136f9fc1cbd7041fd6a07; C4-02B 4057ba7ec219c60e0e183d0115647e35c4698cb1.
- Labs source 05858a54e9f58eb3ce92b327a66bb7d2e0046190; FPC 3.2.5; RTL allocator for benchmarks; dynamic SQLite 3.54.1 source ID 2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1; OpenSSL 4.1.1; Ryzen 9 6900HX, 16 logical CPUs; cpu0 governor powersave.
- Raw evidence retained privately; only aggregate results published.

## Correttezza
| Revision | Groups | Assertions | Failed |
|---|---:|---:|---:|
| Official | 21 | 211851044 | 0 |
| C1 | 21 | 211828695 | 0 |
| C2 | 21 | 211439128 | 0 |
| C3 | 21 | 211655847 | 0 |
| C4-01 | 21 | 211702926 | 0 |
| C4-02B | 21 | 211592172 | 0 |
| Total | 126 | 1270069812 | 0 |

Tutti i 130 probe Lab 53E superati, 4.270/4.270 asserzioni; 65 report HeapTrc debug con zero blocchi residui. Verificati indipendentemente gli stessi 21 gruppi ufficiali e zero fallimenti per ogni revisione. È la suite headless configurata, non tutte le integrazioni opzionali. La baseline non implementa l'API di recovery C1; i probe specifici C1+ si applicano ai candidati.

## Prestazioni

Tutti i 450 log benchmark sono stati riletti indipendentemente (24 blocchi misurati abbinati per dimensione, oltre ai warmup). Tempi coincidenti con samples.tsv e tutte le righe temporali di pairwise.tsv. Source ID, permutazioni delle fasi e ordine delle varianti coerenti con lo schedule. Valori negativi indicano costo inferiore. Le mediane paired non sono rapporti fra mediane assolute.

### 100.000 righe: variazione paired rispetto all'originale
| Metric | Official | C1 | C2 | C3 | C4-01 | C4-02B |
|---|---:|---:|---:|---:|---:|---:|
| Insert | 0% | +7.570% | +4.762% | +6.102% | +5.147% | +6.864% |
| Sparse head 1% | 0% | +26.061% | +22.686% | +21.390% | +16.424% | +27.603% |
| Dense 100% | 0% | +2.609% | +3.511% | +6.791% | +2.779% | +3.299% |
| Singolo first | 0% | +41.201% | +24.149% | +22.585% | +30.764% | +31.871% |
| Singolo middle | 0% | +33.084% | +26.416% | +27.833% | +27.664% | -27.536% |
| Singolo last | 0% | +30.700% | +26.588% | +22.520% | +26.111% | -41.142% |
| Sparse tail 1% | 0% | +23.314% | +18.265% | +19.048% | +19.876% | -29.854% |
| 100 flush idle | 0% | +7.005% | +6.443% | -38.078% | -40.723% | -38.882% |
| Peak RSS (corretto) | 0% | +15.735% | +13.006% | +12.848% | +12.892% | +12.828% |

### 100.000 righe: mediane assolute (microsecondi, RSS KiB)
| Metric | Official | C1 | C2 | C3 | C4-01 | C4-02B |
|---|---:|---:|---:|---:|---:|---:|
| Insert | 50356 | 54259.5 | 53043 | 53465.5 | 53073 | 53500 |
| Sparse head 1% | 2502 | 3104 | 3010 | 2968 | 2905 | 3127.5 |
| Dense 100% | 77617.5 | 79894.5 | 80127.5 | 82671.5 | 79705.5 | 79911 |
| Singolo first | 1268 | 1850 | 1638.5 | 1644 | 1636.5 | 1750.5 |
| Singolo middle | 1389 | 1829.5 | 1712 | 1779.5 | 1833.5 | 1079.5 |
| Singolo last | 1523 | 1827.5 | 1986 | 1803.5 | 1789 | 755.5 |
| Sparse tail 1% | 2401 | 2970 | 2851 | 2871.5 | 2900.5 | 1682 |
| 100 flush idle | 44896.5 | 50799.5 | 47310 | 27434 | 26903.5 | 27559 |
| Peak RSS (corretto) | 36114 | 41804 | 40790 | 40760 | 40772 | 40754 |

### Candidato finale per cardinalità
| Metric | 1k vs official | 10k vs official | 100k vs official | 100k paired IQR | Faster / lower RSS pairs at 100k | 100k vs C4-01 |
|---|---:|---:|---:|---|---:|---:|
| Insert | +2.593% | +8.997% | +6.864% | 5.325% to 8.185% | 0/24 | +0.716% |
| Sparse head 1% | +6.937% | +15.984% | +27.603% | 14.550% to 36.710% | 1/24 | +3.372% |
| Dense 100% | +2.238% | +1.328% | +3.299% | 1.916% to 4.224% | 1/24 | +0.337% |
| Singolo first | +11.111% | +43.783% | +31.871% | 18.063% to 49.999% | 2/24 | -4.352% |
| Singolo middle | 0.000% | +5.409% | -27.536% | -29.907% to -11.425% | 21/24 | -43.408% |
| Singolo last | -1.613% | -28.992% | -41.142% | -54.504% to -39.493% | 23/24 | -56.340% |
| Sparse tail 1% | -1.429% | -6.406% | -29.854% | -32.069% to -27.744% | 24/24 | -42.314% |
| 100 flush idle | -43.405% | -42.741% | -38.882% | -44.921% to -33.920% | 24/24 | +1.356% |
| Peak RSS (corretto) | +0.427% | +5.798% | +12.828% | 12.460% to 13.105% | 0/24 | -0.191% |

## Difetto di reporting

Il summarizer originale usava re.findall in one(): con un solo gruppo Python restituisce una stringa, quindi hwm[0] selezionava la prima cifra. Le colonne RSS di samples.tsv e dei riepiloghi originali sono invalide (es. 3 o 4 KiB). Tutti i 450 valori VmHWM completi sono stati recuperati dai log e ricalcolati. one() corretto usa finditer e Match.groups() uniformemente. Il test di regressione del parser copre gruppi singoli, multipli, mancanti e duplicati. Lo script corretto nel repository non è ancora stato rieseguito sulla workstation; il ricalcolo indipendente dai log stabilisce i valori corretti. Nessun tempo è cambiato; l'archivio originale rimane immutato.

## Decisione e limiti

C4-02B è un'ottimizzazione qualificata per workload specifici: rispetto all'originale a 100k, middle -27,536%, last -41,142%, sparse tail -29,854%, idle -38,882%. Rispetto a C4-01, middle -43,408%, last -56,340%, sparse tail -42,314%, tutti più veloci in 24/24 coppie. Insert, first-dirty, sparse head e dense restano più lenti dell'originale; RSS +12,828%. C4-01 vs C3 dense -3,668% in questa sessione (23/24 più veloci), diversamente dal piccolo overhead precedente: non è una dimostrazione di accelerazione generale del refactoring. Il fast path clean-flush di C3 spiega il miglioramento idle. Non misurati costo end-to-end delle mutazioni, durata del lock, distribuzione dirty casuale o throughput delle cancellazioni. Governor powersave diverso dalla precedente sessione performance; i confronti abbinati valgono per questa sessione. IQR descrittivo, non intervallo di confidenza. Conservare tutti i pin e revisionare separatamente l'integrazione. Nessun merge o push upstream.
