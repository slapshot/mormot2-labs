# Lab 54H3 — Scalabilità pool nativo (MT03)

CANDIDATE / NOT_RUN. 16 job CPU indipendenti, 4 milioni di iterazioni ciascuno, seriale diretto vs TSynThreadTasks 1/2/4/8/16 worker. Tre round ad ordine alternato, 18 misure, 720 assertion dal chiamante, oracolo aritmetico indipendente. Registra thread distinti osservati e picco di job attivi, limitati alla dimensione richiesta del pool; non equivalgono a CPU residenti simultaneamente. Misura submission, esecuzione e join; creazione/distruzione pool escluse, eventuale avvio lazy incluso. DEBUG/HeapTrc e benchmark -O2 separati. Mediana e speedup rispetto al seriale; nessuna soglia arbitraria. Workload sintetico, non throughput produttivo.

MT03 DEBUG/O2 720/720 ciascuno; speedup mediano O2 6,40x a 8 e 6,45x a 16 worker. [Complete campaign / Campagna completa](../../docs/evidence/lab54/mt-complete-campaign/qualification.md).
