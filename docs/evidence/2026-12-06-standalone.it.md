# Prima qualificazione standalone — 6 dicembre 2026

Revisione qualificata: `b18511cdaaa64e30104c70ac3a786df28a310558`. FPC 3.2.5, Linux x86_64 (Arch/Omarchy), mORMot2 2.4.18232, pin `ead6470c0c4abba78c11ca8bc157e5cfee804972`, sorgenti framework puliti secondo il controllo dell'operatore.

| Gate | Risultato |
|---|---:|
| Compilazione programmi | 60/60 |
| Suite native | 51/51 |
| Asserzioni | 18.926 |
| Fallite | 0 |
| HeapTrc | 51/51 |
| Test esterni Lab 30 e 31 | 9/9 |
| Durata test esterni | 0,447 s |

Fonte: output e riepilogo console forniti dall'operatore. Build interrotta inizialmente al Lab 30B; collisione del nome Run corretta al commit sopra indicato e build ripresa fino all'ultimo programma. Non è una ricompilazione da zero in un unico comando. Hash dei binari e report HeapTrc originali non acquisiti separatamente. Nessun log grezzo, nome utente, hostname o percorso personale pubblicato. Non è un benchmark release né una qualifica Debian. I nuovi harness aggiunti dopo questa revisione non sono coperti dal risultato.
