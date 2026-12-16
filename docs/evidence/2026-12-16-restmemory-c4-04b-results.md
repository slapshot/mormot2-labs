# C4-04B — Realistic workload matrix, 10k/100k PASS

16 December 2026. Archive RESTMEMORY-C4-04B-9oEQeMPH.tar.xz SHA-256 8259ff611796f861fd52a674054c87d7cc4dd826e73f38d2af64acc7eedc69ab verified against supplied checksum. Runner and analyzer SHA-256 match plan. EXIT=0; 39 native logs, 1,281 assertions without failures, 14 HeapTrc reports with zero unfreed blocks, 78 benchmark processes. Independent replay of archived analyzer returned 0 and reproduced samples.tsv, paired-deltas.tsv, summary.tsv and peak-rss.tsv byte-for-byte. 864 measured workload observations, 1,728 paired contrasts, 144 summary groups and 72 RSS samples. All 78 benchmark logs pass the exact SQL oracle and selection digest checks. No framework change.

## Results at 100k: paired median flush delta (%)

| Pattern | Dirty % | C4-02B vs Official | C4-02B vs C4-01 |
|---|---:|---:|---:|
| Random | 0.1 | +31.16 | +1.23 |
| Random | 1 | +26.95 | +0.24 |
| Random | 10 | +1.14 | -0.29 |
| Random | 50 | -1.57 | -1.38 |
| Clustered | 0.1 | +5.95 | -18.29 |
| Clustered | 1 | +3.69 | -14.31 |
| Clustered | 10 | +0.80 | -3.28 |
| Clustered | 50 | -2.33 | +0.28 |
| Alternating | 0.1 | +26.25 | -1.56 |
| Alternating | 1 | +21.09 | -1.84 |
| Alternating | 10 | +2.92 | -0.95 |
| Alternating | 50 | -2.92 | -0.05 |

At 10k, C4-02B vs Official ranges from +42.22% random 0.1% to -2.66% random 10%. C4-02B vs C4-01 clustered 0.1% -9.43%. Absolute sample medians, IQRs and faster/slower counts retained in TSVs. Paired medians are not ratios of absolute medians.

At 100k random 0.1%: C4-02B median 2,794 us flush and 164.5 us Retrieve+Update; median first dirty ID 877 and theoretical 298,249 visits for 100 modified objects. Clustered 0.1%: 2,055.5 us flush, 141.5 us mutation, first ID median 14,305, theoretical 271,393 visits. Alternating 0.1%: 2,720 us flush, 158.5 us mutation, theoretical 298,857 visits. These counts derive from the algorithm and seed order, not active counters. Dense random 50%: 41,453 us flush, 39,485 us mutation. C4-02B paired mutation medians vs Official at 100k range -6.08% to +2.35%; no claim of equivalence or statistically significant improvement.

Peak RSS median KiB (whole process, including SQL oracle and workload arrays): at 10k Official 12,456, C4-01 13,228, C4-02B 13,228; at 100k Official 34,194, C4-01 37,532, C4-02B 37,558. These are absolute medians, not paired deltas.

## Interpretation and next gate

Prefix reuse helps clustered sparse updates, but most random/evenly spaced sparse selections begin near the array head, leaving nearly three full traversals. This is directional evidence for dirty-index research; no actual dirty-index candidate evaluated. Official does not offer identical recovery semantics. At high density flush differences are smaller and total mutation cost matters. Workload is deterministic synthetic Retrieve+Update, not a production trace; SQL oracle affects cache/memory outside timing. CPU2, core1, sibling 3, amd-pstate-epp powersave, fixed affinity; no identical-binary control in this matrix, no causal claims about CPU frequency. Descriptive 12 paired blocks per scenario, not definitive equivalence qualification. A2 profiling remains NOT_QUALIFIED.

Next: run the existing immutable runner cb3bf2371f9159d3faae38ad18ddc4e509333945 with RESTMEMORY_LARGE=1 on the same host, subject to memory checks and 4 GiB per-process virtual-address bound. 21 processes, six measured three-way blocks; exploratory 1M only. Do not mix with 10k/100k samples as equal-repetition estimates. Then C4-04C, including Add/Update/Delete/Flush end-to-end before C5. No merge or baseline modification.
