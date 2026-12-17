# Lab 54H3 — Scalabilità pool nativo (MT03)

CANDIDATE / NOT_RUN. 16 job CPU indipendenti, 4 milioni di iterazioni ciascuno, seriale diretto vs TSynThreadTasks 1/2/4/8/16 worker. Tre round ad ordine alternato, 18 misure, 666 assertion dal chiamante, oracolo aritmetico indipendente. Misura submission, esecuzione e join; creazione/distruzione pool escluse, eventuale avvio lazy incluso. DEBUG/HeapTrc e benchmark -O2 separati. Mediana e speedup rispetto al seriale; nessuna soglia arbitraria. Workload sintetico, non throughput produttivo.
