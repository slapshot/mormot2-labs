# C5-05 — 1M diagnostic results and baseline clarification (17 December 2026)

Archive `RESTMEMORY-C5-05-DIAG-MEvInkzO.tar.xz`, independently verified SHA-256 `fcea6a4c3f633597c4a75c444735c97dfd77f07729a6446483ca9dc13da92ccd`. Gate exit 0. Runner SHA-256 `801cb821004b650fda90b98c816425b9778d93f7076051204527e4f2c90be434`. Candidate `4d87dbe15ff43245251da0e01ec7e4176a8739ac`, R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`, C4-02B baseline `4057ba7ec219c60e0e183d0115647e35c4698cb1`, lab `cfe442bca48a695571a8f29734ca2ce75be3622e`. All 30 fixed-mixed logs contain SQL oracle PASS; all 35 report rows independently recomputed from raw logs (medians, paired deltas, ranges and faster counts). Six debug probes, 9,458 passing assertions, six clean HeapTrc, exit 0. No full correctness or confirmatory qualification of C5-05 claimed.

| Fixed flush variant | Median us |
|---|---:|
| C4-02B | 26771 |
| R1 disabled | 31657 |
| C5-05 disabled | 27791 |
| R1 indexed | 493 |
| C5-05 indexed | 527 |

Paired median changes (candidate versus reference): disabled versus R1 -11.937% (5/5 faster, range -21.199% to -1.581%); disabled versus C4-02B +3.751% (0/5 faster, range +0.194% to +16.607%); disabled fixed combined +3.883%, mixed +2.139%, idle100 +4.487%, seed flush +4.517% versus C4-02B. Indexed versus C4-02B fixed flush -98.039%, fixed combined -97.412%, mixed -52.703%, idle100 -99.998%; indexed versus R1 fixed flush -0.920%, mixed +5.522%. All three capture symbol files empty; no assembly-level causal claim. Five pairs are descriptive, not a passed noninferiority gate.

## Baselines and decision

Disabled refers to Stable-ID Dirty Index opt-out, not disabling tracking or persistence. C4-02B is an earlier experimental implementation (C1 recovery, C2 allocation changes, C3 early dirty discovery, C4 clean prefix reuse), not official mORMot2. Frozen upstream is `80bfb37efa3dadca3d91ba789af220b55e46dc87`. Historical [C4-03 unified evidence](2026-12-15-restmemory-c4-03-unified-results.it.md) compares C4-02B directly against upstream at 100k: insert +6.864%, sparse head 1% +27.603%, dense +3.299%, first +31.871%, middle -27.536%, last -41.142%, sparse tail -29.854%, idle100 -38.882%, corrected peak RSS +12.828%. These are different workloads and sessions; do not compound percentages to infer C5-05 versus upstream. C5-04 remains NOT_QUALIFIED; C5-05 remains diagnostic-only, promising with residual scan overhead. Before further optimization, establish a small direct upstream/C4-02B/C5-05 comparison with common workloads and pinned revisions; distinguish added safety semantics from algorithmic overhead. No repeat of the 1,230-process campaign, no changes to framework or previous thresholds, no upstream-ready claim or merge. Raw archive retained externally.
