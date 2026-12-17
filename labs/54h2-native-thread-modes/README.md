# Lab 54H2 — Native Run/RunWait modes (MT02)

Frozen official baseline bf51968f4862d197727495dcf264783830fbb0d8. No EP01 patch dependency. CANDIDATE / NOT_RUN. FPC 3.2.5 Linux x86_64.

Three published methods, 15 expected assertions per invocation. Compare default Run, explicit inline and ForcedThreaded, with/without --multithread. Verify actual thread identity and result after join. LAB_MT02_EXPECT=off/on enforces the framework switch; unset permits either. --multithread enables threaded calls on suitable hosts, not automatic parallel execution of published methods. The explicit on gate needs more than two logical CPUs. Worker checks are performed by the caller. Timings are diagnostic.

Initial campaign: [partial evidence](../../docs/evidence/lab54/mt01-initial-campaign/qualification.md). OFF 15/15 and HeapTrc PASS. ON NOT_RUN after harness diagnostic gate error; corrected parser pending full rerun.

MT02 OFF and ON verified, each 15/15 and HeapTrc PASS. [Complete campaign / Campagna completa](../../docs/evidence/lab54/mt-complete-campaign/qualification.md).
