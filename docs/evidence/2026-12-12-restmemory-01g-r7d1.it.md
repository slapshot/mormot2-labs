# R7D1 — Diagnosi fallimento flush sparso (NON ESEGUITO)

R7D si ferma nella baseline. Stessi pin e carico da 1000 record, build debug O1/HeapTrc e release O2 (4 build), tre modalità ciascuna: server normale senza logging, normale con TSynLog verbose, sottoclasse osservatrice con prefix batch, conteggio, status/esiti o eccezione. Dodici esecuzioni anche in caso di fallimento runtime; exit, source ID e heap registrati. Nessun risultato prestazionale: logging/strumentazione perturbano tempi. Fase, ultimo errore SQL e stato transazione riportati; l'ultimo errore può essere vuoto o precedente, confrontare con log/observer. Nessuna modifica framework. R7D bloccato finché non isoliamo la causa. Da eseguire.

## Esito runtime — 12 dicembre 2026 — FAIL (diagnostica completata)

SHA256 verificato `6bfb14bc7d823444d70c46a591f8b7e2822be4ace953e26b83b58e875700ec7d`. Labs `d7baca3e5202636f09fac142b9b4a9c0c43e9b07`, AB 37b28c0a e ABC1 09a97573 ripristinati esattamente in negozio; FPC 3.2.5 e SQLite 3.54.1 alt1, 12 source ID e hash binario conformi. Quattro build, wall 10 s. Debug 6/6 PASS e zero blocchi non liberati; release 0/6 PASS; exit 1. Governor performance, a casa R7D powersave.

Observer debug: dieci update Amount `"u02",[1,1001],...`. Release AB: `"u00",[1],"u01",[2,"row-2"],[3,"row-3"],"u03",[4,"row-4",1004],"u02",[5,1005]`; ABC1 maschere diverse. Entrambi ESqlite3Exception su `update LabMemoryItem set  where RowID=?`. Insert iniziali riusciti. Maschere errate prima del parsing SQLite: causa immediata identificata, origine non ancora stabilita. Non attribuire a FPC senza separare ottimizzazione, debug e HeapTrc. Rischio di campi errati anche senza eccezione. R7D2 controlla maschere byte per byte e separa O1/O2 e HeapTrc.
