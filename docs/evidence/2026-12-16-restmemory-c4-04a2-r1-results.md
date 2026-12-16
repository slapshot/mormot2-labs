# C4-04A.2-R1 — Diagnostic PASS, A2 budget remains NOT_QUALIFIED

16 December 2026. Archive RESTMEMORY-C4-04A2-R1-9eKAqeAY.tar.xz SHA-256 ef70c500d0db3a01bd792ff5ea67e3d6b3a94df1f5fe9f980e50c3d6c7d806f3 independently verified against supplied checksum. Runner SHA-256 matches plan. EXIT=0; 65 native logs, 2,135 assertions zero failures, 13 clean HeapTrc reports, 52 benchmark logs. Isolated replay of archived Python analyzer returned 0 and reproduced samples.tsv, phase-samples.tsv, paired-deltas.tsv and diagnostic-summary.tsv byte-for-byte (local Python startup emitted unrelated environment warmup warning). 12 measured 100k four-way blocks, 384 workload observations and paired deltas, 192 phase samples.

## Negative control

Recorded Clean and Disabled storage object SHA-256 both 20be94074ac222aa285766e3196e36d48ab15722009b309ec0e9ebd681ba02bb; executable SHA-256 both ecf977875f8de96ae211d67819bd172a48e22e0c44824b98b3b70894a317a243; archived hot disassemblies identical, diff zero bytes. Actual binary bytes were not included, only hashes and disassembly. Despite equal hashes, paired medians differ, showing non-code variation (including process environment/order). No quantitative attribution of observer cost by subtracting control medians.

| Workload | Clean to Disabled % | Disabled to Coarse % | Disabled to Full % | Coarse to Full % |
|---|---:|---:|---:|---:|
| Insert | 0.49 | 0.33 | -0.47 | -0.76 |
| Dense | -1.01 | 1.35 | 3.01 | 2.06 |
| Sparse head | 0.11 | -1.37 | -2.76 | -4.46 |
| Sparse tail | 3.19 | 6.98 | 3.66 | -3.36 |
| Single first | 8.43 | 4.75 | 9.39 | 6.65 |
| Single middle | 0.12 | 9.45 | 9.66 | 1.20 |
| Single last | 4.26 | 4.21 | 8.73 | 3.02 |
| Idle100 | 1.45 | 12.60 | -0.79 | -5.12 |

IQRs are in archived diagnostic-summary.tsv. Coarse does not consistently improve full overhead. These exploratory 12-block contrasts do not satisfy the A2 24-pair inference policy.

## Code generation and macro phases

Symbol sizes in bytes from nm (excluding alignment, profile helper and other symbols):

| Symbol | Clean/Disabled | Coarse | Full |
|---|---:|---:|---:|
| CaptureTrackedChanges | 1543 | 1851 | 2035 |
| GrowExpected | 209 | 256 | 318 |
| SendTrackedChanges | 243 | 263 | 296 |
| CompleteTrackedChanges | 207 | 255 | 255 |
| TrackChangesAndFlush | 1383 | 1754 | 1754 |
| Sum | 3585 | 4379 | 4658 |

Active instrumentation changes compiled routines; size alone does not establish a performance cause.

| Workload | Coarse capture us | Full capture us | Coarse wire/send/validate us | Full wire/send/validate us |
|---|---:|---:|---:|---:|
| Insert | 26249 | 26147.5 | 27929 | 27792 |
| Sparse head | 2297.5 | 2387.5 | 825 | 827.5 |
| Sparse tail | 1051 | 936.5 | 747 | 736 |
| Dense | 9458.5 | 9545 | 69048 | 71059 |
| Single first | 2084.5 | 2298 | 48.5 | 47 |
| Single middle | 1166 | 1195 | 39.5 | 40 |
| Single last | 922.5 | 943 | 38.5 | 37 |
| Idle (last call) | 234 | 258 | 0 | 0 |

Coarse and full agree qualitatively that capture dominates single-row workloads and persistence dominates dense. Do not equate macro-phase timing with pure scan time or use these estimates as qualified absolute clean timing.

## Environment and decision

CPU1 shares physical core 0 with CPU0 (thread_siblings_list 0-1), amd-pstate-epp powersave. Measured-block median prelaunch kHz: clean 4563304.5, disabled 4649534, coarse 3670684.5, full 2947713.5. Not actual in-phase frequencies; confounding remains. perf skipped: unavailable or insufficient permissions/events, no hardware counter evidence. No governor or SMT changes.

Proposed next step: close the diagnostic investigation as sufficient for directional research, explicitly retain A2 NOT_QUALIFIED; move to C4-04B using uninstrumented qualified pins, random/clustered/alternating dirty distributions and cardinalities up to 1M subject to memory safety, deterministic seeded matched blocks and independent SQL oracle. Select a logical CPU away from core 0 when available, record sibling activity and frequency policy, use identical-binary negative control and optional controlled governor experiment with explicit approval only. Keep full/coarse timings diagnostic, not primary evidence. C4-04B runner not yet implemented. No merge, algorithm change or upstream submission.
