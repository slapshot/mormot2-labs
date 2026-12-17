# Lab 54H3 — Native task pool scaling (MT03)

Frozen official baseline bf51968f4862d197727495dcf264783830fbb0d8. No EP01 patch dependency. CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64.

16 independent CPU jobs, 4,000,000 iterations each. Direct serial vs explicit TSynThreadTasks pools with 1/2/4/8/16 workers, three rounds alternating order. 18 measurements, 720 caller assertions, exact independent closed-form result per job. Record distinct observed thread identities and peak active jobs, bounded by the requested pool size. These are execution observations, not simultaneous CPU residency. Pool construction/destruction excluded; submission, execution and join included (lazy startup may still be included). DEBUG/HeapTrc correctness and separate -O2 benchmark without HeapTrc. No performance threshold; report median and speedup relative to direct serial. Synthetic CPU workload, not automatic suite parallelization or product throughput.

MT03 DEBUG/O2 each 720/720; O2 median speedup 6.40x at 8 and 6.45x at 16 workers. [Complete campaign / Campagna completa](../../docs/evidence/lab54/mt-complete-campaign/qualification.md).
