# C4-04B — 1M gate PASS; transition to C5

16 December 2026. Archive RESTMEMORY-C4-04B-PgDS260s.tar.xz SHA-256 e12f8a3f6777c513322dadbdf4c2303ddde467ee9fe99c19194e007245fd6883 verified against supplied checksum. Runner and analyzer hashes match C4-04B plan. EXIT=0; 39 native logs, 1,281 assertions without failures, 14 clean HeapTrc reports, 21 benchmark processes, 216 measured workload observations, 432 paired contrasts, 72 summary rows, 18 RSS samples. Isolated replay returned 0 and reproduced all four TSVs byte-for-byte; unrelated local Python startup warning did not affect results. CPU2/core1/sibling 3, powersave, same fixed pins.

## 1M paired median flush change (%; six measured blocks)

| Distribution | Dirty % | C4-02B vs Official | C4-02B vs C4-01 |
|---|---:|---:|---:|
| Random | 0.1 | +57.57 | +0.49 |
| Random | 1 | +28.88 | -0.02 |
| Random | 10 | +5.50 | -2.27 |
| Random | 50 | +0.95 | -3.01 |
| Clustered | 0.1 | +51.55 | -6.06 |
| Clustered | 1 | +38.45 | -5.21 |
| Clustered | 10 | +3.10 | -5.61 |
| Clustered | 50 | -1.62 | -3.67 |
| Alternating | 0.1 | +57.73 | -0.28 |
| Alternating | 1 | +26.69 | -1.32 |
| Alternating | 10 | +6.65 | -0.49 |
| Alternating | 50 | -11.12 | -2.68 |

C4-02B random 0.1% median: 30,060.5 us flush, 1,390.5 us Retrieve+Update, 2,999,567 theoretical visits for 1,000 dirty objects. At 100k corresponding medians 2,794 us, 164.5 us, 298,249 visits for 100 dirty objects. Fixed density changes N and K simultaneously; not a fixed-K experiment. At 1M random 50%: 474,571 us flush, 483,194 us mutation. Peak whole-process RSS medians KiB: Official 251,126, C4-01 272,314, C4-02B 272,330; maxima 251,172 / 286,748 / 286,752. Descriptive only, includes fixture/oracle memory, Official has different recovery semantics.

## Decision

Stop additional baseline-only campaigns: C4-04B evidence at 10k/100k/1M is sufficient to motivate a dirty-index candidate. A2 profiling remains NOT_QUALIFIED; no claim of absolute phase precision or hardware counter results. Fold C4-04C end-to-end operation-cost and C4-05 low-risk alternative evaluation into the C5 candidate-vs-C4-02B qualification, rather than requiring two more standalone baseline campaigns. Retain all correctness and recovery gates. No assertion that a new index will be faster until paired candidate measurements. Documentation should present a short narrative with links to evidence, not repeat every raw table.
