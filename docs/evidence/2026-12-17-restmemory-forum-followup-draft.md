# Forum follow-up — draft, not posted

Thread: https://synopse.info/forum/viewtopic.php?id=7634

Thank you, Arnaud, for the clarification and for the fix in fdf0c21f9. I understand the intention to keep TrackChanges a lightweight, best-effort background persistence mechanism rather than a transactional replication engine.

While the discussion was taking place, I continued the separate performance investigation through C4 and C5. In C4, I separated capture, transmission and completion to make the individual costs easier to study, and reused the clean prefix of the resident array. In C5, I investigated an optional Stable-ID Dirty Index: register dirty row IDs, resolve them to current slots at flush time, preserve the original operation order, and fall back to a contiguous scan when the number of registered IDs becomes too large.

The first hardened C5 candidate passed the correctness tests but did not satisfy all of the pre-defined performance criteria. In particular, its shared capture loop introduced overhead even with the index disabled. C5-05 moves the selection of scan or indexed traversal outside the hot loops and restores the contiguous pointer traversal.

In a focused diagnostic at one million resident rows and 100 modified rows, with five measured paired repetitions, the median flush was 26.771 ms for our earlier C4-02B baseline, 27.791 ms for C5-05 with indexing disabled, and 0.527 ms with indexing enabled. The indexed improvement is specific to this sparse workload. The remaining paired median disabled overhead is 3.75% against C4-02B. These are exploratory engineering results, not a comparison against your new upstream fix or a claim of general qualification.

I agree that the recovery policy and the algorithmic optimization are separate concerns. I have therefore opened an independent research branch from fdf0c21f9 to explore whether the Dirty Index can be integrated without bringing in our snapshot, explicit recovery API or any additional retry policy. The goal is to preserve your existing BATCH error detection, ordering and best-effort semantics, with no change to default behavior.

I would appreciate your opinion on whether an optional, bounded dirty-ID index would be of interest in mORMot2, especially for large in-memory storages with sparse updates and frequent clean flushes.

No new upstream candidate or benchmark result is claimed here; the integration is still being designed and must be tested separately.

Thanks again for your feedback.

Antonio

---

Editorial note: do not post this automatically. If posting after UPDI-01, replace the final status paragraph with verified results and exact revision links; do not imply that C5-04 passed or compare the C5-05 numbers directly to fdf0c.
