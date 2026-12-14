# RESTMEMORY-UPSTREAM-01C-C3-R1 — PASS verificato

14 dicembre 2026. [Evidenza inglese e tabella completa](2026-12-14-restmemory-upstream-01c-c3-r1.md).

C3 evita la creazione del batch sul percorso pulito e riusa il prefisso pulito nel passaggio INSERT; UPDATE e contratto C1/C2 invariati. Costruttore spostato sotto lock: rientranza e lifecycle aperti.

Exit 0. Checksum, 24 esecuzioni native, 13 HeapTrc senza blocchi residui, 300 log benchmark e 15 righe aggregate verificati indipendentemente. 598/598 asserzioni C3 debug/release più 21/21 edge C2 e 21/21 edge C3: 640 complessive. A 100k C3 rispetto all'ufficiale: insert +5,793%, sparse +16,854%, dense +1,357%, idle −38,095%, HWM +11,990%. C3 rispetto a C2: +0,107%, −0,867%, −0,193%, −41,020%, −0,780%. Miglioramento netto idle, HWM consistente; nessuna affermazione di miglioramento generalizzato su insert/sparse/dense. Misure in memoria, non durabilità o contesa. Variazioni mediane per coppia.

- Official 80bfb37efa3dadca3d91ba789af220b55e46dc87
- C1 0b6e475c8411e7528cd336cc32c22faa8b68553d
- C2 83dcba688640c8632d0f9fa082faab9ed1ce5f8e
- C3 e2b75fd6530e1cbe865f0d740ac51875595d7bd0 (local candidate)
- Labs 512f0f37d4a5366a96896b997746f9db0e14fe46; edge source isolated export with additional probe
- Archive SHA256 dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938
- C3 storage unit SHA256 c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e
- C3 release binary SHA256 8eaca32dc220c290b547825d51118317c76b5163d8681f12f7b637d40c6d0f51

Congelare C3 e qualificare suite ufficiale headless sulla baseline e C3, stessa configurazione; esplicitare dipendenze/skip e fallimenti baseline, regressioni A/B/D, Labs estesi, Debian 13, review lifecycle/rientranza. Poi paper con grafici. Nessun merge o modifica ai prodotti.