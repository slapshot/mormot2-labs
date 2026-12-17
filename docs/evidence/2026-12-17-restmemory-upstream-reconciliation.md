# RESTMEMORY — upstream response and historical evidence reconciliation (17 December 2026)

## Upstream pins and forum

- Initial reproduction: 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff (historical lab).
- Historical official benchmark baseline: 80bfb37efa3dadca3d91ba789af220b55e46dc87 (14 December, A/B/D fixes).
- New official BATCH detection fix: [fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8](https://github.com/synopse/mORMot2/commit/fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8), 16 December, version 2.4.18786.
- Official master observed 17 December: 5f2daee92d10ebb62ea6fb06da7830a9e5aeaa16; storage unit blob 9bbe8e7b10f78beab4566e099df3b758018e7143 identical to fdf0c.
- [Forum discussion 7634](https://synopse.info/forum/viewtopic.php?id=7634), retrieved and read: maintainer confirms per-operation BATCH error detection defect, chooses best-effort persistence and application-driven reconciliation, no automatic retry or retained unresolved state. Preservation of dirty work when construction fails before transmission is explicitly left open as a possible separate improvement.

## Source comparison

fdf0c keeps two pointer scans, consuming dirty masks during preparation; checks rejected operation creation, HTTP status, result length and result values, using DeleteCount/AddCount to distinguish positive insert IDs from HTTP_SUCCESS for delete/update. Admission and running flag protected by storage lock; sending outside lock. New StorageTrackChangesFailure regression covers rejected and partially applied batches and subsequent flushes. Does not implement recovery state, exact expected forced ID matching, idle clean-prefix discovery or dirty index.

C5-05 (4d87dbe15ff43245251da0e01ec7e4176a8739ac) retains explicit recovery snapshot, exact expected IDs, callback protection, dirty-mask publication after capture, and optional indexed traversal. Different semantics; do not compare overhead as if these were identical guarantees. No automatic replay in either implementation. C5-05 full correctness and performance qualification remain open; C5-04 NOT_QUALIFIED unchanged.

## Reuse historical measurements

- [C4-03 unified six-variant evidence](2026-12-15-restmemory-c4-03-unified-results.it.md): 450 logs, 24 paired measured blocks per size, original 80bfb37 vs C1/C2/C3/C4-01/C4-02B, 1k/10k/100k. Includes absolute times, paired deltas, corrected RSS, and historical raw archive SHA-256. At 100k original -> C4-02B: idle100 44896.5 -> 27559 us; single middle 1389 -> 1079.5 us; single last 1523 -> 755.5 us; sparse head 1% 2502 -> 3127.5 us; dense 77617.5 -> 79911 us.
- [C4-02B audit archive](RESTMEMORY-C4-02B-audit.tar.xz) and [checksum](RESTMEMORY-C4-02B-audit.tar.xz.sha256) are tracked in Git, with 150 samples for C4-01 vs C4-02B.
- [C5-04 complete results](2026-12-16-restmemory-c5-04-results.md), [C5-05 100k](2026-12-16-restmemory-c5-05-diagnostic-100k-results.md), [C5-05 1M](2026-12-17-restmemory-c5-05-diagnostic-1m-results.md): fixed K and realistic comparisons against C4-02B, not original. Full raw archives held externally per evidence notes; no claim all raw TSVs are tracked in Git.
- C4-03 historical archive: RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3.tar.xz, SHA256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7. Existing historical measurements can be reused as published without new executions. No chaining of incompatible workloads or cross-session medians as paired evidence.

## Decision

Freeze all prior results and the C5-05 candidate. The relevant new upstream comparator is fdf0c, not just 80bfb37. No measurements of fdf0c are established in the inspected historical evidence. Before further source edits, consider a minimal independent upstream-oriented dirty-index/clean-path design retaining maintainer best-effort semantics, distinct from recovery research. It is an architectural option, not an implemented or qualified patch. If new performance measurements become necessary, only common-workload targeted comparisons using frozen upstream and candidate revisions; no repetition of C5-04 solely to seek PASS. No code change, merge, or upstream submission in this review.
