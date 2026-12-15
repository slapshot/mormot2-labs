# RESTMEMORY-C4-03 — unified six-way results

**Status: executed; native and official headless gates PASS; timing comparison independently validated; RSS reporting defect identified and corrected from raw samples.** No production or upstream integration.

## Provenance
- Evidence archive: RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3.tar.xz; SHA-256 495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7; gate exit 0.
- Executed campaign revision: 3d4c77b2d4aaca7b53c3d142e848d960bf1fff9d; executed runner SHA-256 d16bc573f2bc8b8d13be97260ab2b7a181a6510b84fb779370cc9696cb8a638c; original summarizer SHA-256 ce9987631fce7da094dd3832b97244aa96480b5530fcb2e989bd7cabac86d5ff.
- Framework: official 80bfb37efa3dadca3d91ba789af220b55e46dc87; C1 0b6e475c8411e7528cd336cc32c22faa8b68553d; C2 83dcba688640c8632d0f9fa082faab9ed1ce5f8e; C3 e2b75fd6530e1cbe865f0d740ac51875595d7bd0; C4-01 724ad6d540561ebf7f5136f9fc1cbd7041fd6a07; C4-02B 4057ba7ec219c60e0e183d0115647e35c4698cb1.
- Labs source 05858a54e9f58eb3ce92b327a66bb7d2e0046190; FPC 3.2.5; RTL allocator for benchmarks; dynamic SQLite 3.54.1 source ID 2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1; OpenSSL 4.1.1; Ryzen 9 6900HX, 16 logical CPUs; cpu0 governor powersave.
- Raw evidence retained privately; only aggregate results published.

## Correctness
| Revision | Groups | Assertions | Failed |
|---|---:|---:|---:|
| Official | 21 | 211851044 | 0 |
| C1 | 21 | 211828695 | 0 |
| C2 | 21 | 211439128 | 0 |
| C3 | 21 | 211655847 | 0 |
| C4-01 | 21 | 211702926 | 0 |
| C4-02B | 21 | 211592172 | 0 |
| Total | 126 | 1270069812 | 0 |

All 130 Lab 53E probe executions passed, 4,270/4,270 assertions; 65 debug HeapTrc reports show zero unfreed blocks. The same 21 official group names and zero failures were independently checked for each revision. This is the configured headless suite, not every optional integration. The official baseline does not implement the C1 recovery API; C1+ native probes apply to candidates only.

## Performance

All 450 raw benchmark logs were independently parsed (24 measured six-variant blocks per size plus warmups). Timing values match samples.tsv and all timing rows in pairwise.tsv. Source IDs, phase permutations and recorded variant order match the schedule. Negative percentages mean lower cost. Paired medians are not ratios of absolute medians.

### 100,000 rows: paired change vs official
| Metric | Official | C1 | C2 | C3 | C4-01 | C4-02B |
|---|---:|---:|---:|---:|---:|---:|
| Insert | 0% | +7.570% | +4.762% | +6.102% | +5.147% | +6.864% |
| Sparse head 1% | 0% | +26.061% | +22.686% | +21.390% | +16.424% | +27.603% |
| Dense 100% | 0% | +2.609% | +3.511% | +6.791% | +2.779% | +3.299% |
| Single first | 0% | +41.201% | +24.149% | +22.585% | +30.764% | +31.871% |
| Single middle | 0% | +33.084% | +26.416% | +27.833% | +27.664% | -27.536% |
| Single last | 0% | +30.700% | +26.588% | +22.520% | +26.111% | -41.142% |
| Sparse tail 1% | 0% | +23.314% | +18.265% | +19.048% | +19.876% | -29.854% |
| 100 idle flushes | 0% | +7.005% | +6.443% | -38.078% | -40.723% | -38.882% |
| Peak RSS (corrected) | 0% | +15.735% | +13.006% | +12.848% | +12.892% | +12.828% |

### 100,000 rows: absolute medians (microseconds, RSS KiB)
| Metric | Official | C1 | C2 | C3 | C4-01 | C4-02B |
|---|---:|---:|---:|---:|---:|---:|
| Insert | 50356 | 54259.5 | 53043 | 53465.5 | 53073 | 53500 |
| Sparse head 1% | 2502 | 3104 | 3010 | 2968 | 2905 | 3127.5 |
| Dense 100% | 77617.5 | 79894.5 | 80127.5 | 82671.5 | 79705.5 | 79911 |
| Single first | 1268 | 1850 | 1638.5 | 1644 | 1636.5 | 1750.5 |
| Single middle | 1389 | 1829.5 | 1712 | 1779.5 | 1833.5 | 1079.5 |
| Single last | 1523 | 1827.5 | 1986 | 1803.5 | 1789 | 755.5 |
| Sparse tail 1% | 2401 | 2970 | 2851 | 2871.5 | 2900.5 | 1682 |
| 100 idle flushes | 44896.5 | 50799.5 | 47310 | 27434 | 26903.5 | 27559 |
| Peak RSS (corrected) | 36114 | 41804 | 40790 | 40760 | 40772 | 40754 |

### Final candidate by cardinality
| Metric | 1k vs official | 10k vs official | 100k vs official | 100k paired IQR | Faster / lower RSS pairs at 100k | 100k vs C4-01 |
|---|---:|---:|---:|---|---:|---:|
| Insert | +2.593% | +8.997% | +6.864% | 5.325% to 8.185% | 0/24 | +0.716% |
| Sparse head 1% | +6.937% | +15.984% | +27.603% | 14.550% to 36.710% | 1/24 | +3.372% |
| Dense 100% | +2.238% | +1.328% | +3.299% | 1.916% to 4.224% | 1/24 | +0.337% |
| Single first | +11.111% | +43.783% | +31.871% | 18.063% to 49.999% | 2/24 | -4.352% |
| Single middle | 0.000% | +5.409% | -27.536% | -29.907% to -11.425% | 21/24 | -43.408% |
| Single last | -1.613% | -28.992% | -41.142% | -54.504% to -39.493% | 23/24 | -56.340% |
| Sparse tail 1% | -1.429% | -6.406% | -29.854% | -32.069% to -27.744% | 24/24 | -42.314% |
| 100 idle flushes | -43.405% | -42.741% | -38.882% | -44.921% to -33.920% | 24/24 | +1.356% |
| Peak RSS (corrected) | +0.427% | +5.798% | +12.828% | 12.460% to 13.105% | 0/24 | -0.191% |

## Reporting defect

Original summarizer one() used re.findall: for a single capture group Python returns a string, so hwm[0] selected its first digit. Original RSS columns in samples.tsv and derived summaries are invalid (e.g. 3 or 4 KiB). All 450 complete VmHWM values were recovered from original logs and recomputed. The corrected one() uses finditer and Match.groups() uniformly. A parser regression test covers single and multiple groups and missing/duplicate matches. The patched repository script has not yet been rerun on the workstation; independent recomputation from raw logs establishes the corrected values. No timing data changed, and the original archive remains immutable.

## Decision and limitations

C4-02B is a qualified workload-specific optimization: versus official at 100k, middle -27.536%, last -41.142%, sparse tail -29.854%, idle -38.882%. Versus C4-01, middle -43.408%, last -56.340%, sparse tail -42.314%, each faster in all 24 pairs. Insert, first-dirty, sparse head and dense remain slower than official; RSS is +12.828%. C4-01 vs C3 dense -3.668% in this run (23/24 faster), unlike the earlier small overhead; not a universal refactoring speedup. C3's clean-flush path explains the idle improvement. No end-to-end mutation timing, lock-duration instrumentation, random sparse distribution or deletion throughput measurement in this campaign. The powersave governor differs from the earlier performance-governor run; the matched comparisons apply to this run only. IQR is descriptive, not a confidence interval. Preserve all framework pins and review integration separately. No merge or upstream push.
