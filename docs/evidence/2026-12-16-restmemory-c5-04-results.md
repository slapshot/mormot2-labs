# C5-04 — confirmatory qualification NOT_QUALIFIED (16 December 2026)

Archive RESTMEMORY-C5-03-mPfUzLhg.tar.xz, SHA-256 `1b4c6e3d4e0c87fddb3add6ad34217799866fe08bbe981805c8ae10b53e49d77` independently verified. Raw archive retained externally. Framework R1 `ceb984d9114fe0e8931b49f7ce7d32d8497b179f`, lab `cfe442bca48a695571a8f29734ca2ce75be3622e`, protocol `4e72bf9364dfab9a835e7c187058db0e2711b6bd`, runner SHA-256 `f52c6c42cf8cad5e718e97675227034578cbca4baea58bdadf08ae668ca8efe4`. FULL=1. Exit 3 is the intended engineering rejection, not an interrupted run.

Correctness repeated PASS: 60 probes, 20,122 assertions, 30 clean HeapTrc, official and hardened 21 groups each, 211,550,762 and 211,384,350 assertions respectively, zero failures. All 123 blocks and 1,230 process logs present, execution order matches plan, 40,800 measured observations, 81,600 paired differences, 2,040 summaries, 24,600 state records. Archived analysis/replay logs identical and all five report SHA-256 checks verified. Independent recomputation of all 408 acceptance decisions from paired TSV matches exactly; a local full raw-log analyzer replay exceeded execution time limit, so no independent full replay claim.

## Pre-registered decision

| N | Disabled PASS / 68 | Indexed PASS / 68 |
|---:|---:|---:|
| 10k | 28 | 50 |
| 100k | 29 | 57 |
| 1M | 29 | 48 |
| Total | 86/204 | 155/204 |

241 PASS, 167 NOT_QUALIFIED. Of failures 81 have favorable median budget margins in both chronological halves but fail the rank criterion; 56 have nonnegative medians in both halves, and 30 have mixed half verdicts. Do not equate all failures with proven regressions or dismiss all as noise. No threshold or sample-size changes.

## Descriptive paired median percentage changes vs C4-02B

| Endpoint | 10k | 100k | 1M |
|---|---:|---:|---:|
| Indexed fixed flush | -24.25% | -76.58% | -98.10% |
| Indexed fixed mutation + flush | -16.38% | -67.01% | -97.48% |
| Indexed mixed total | -13.73% | -48.73% | -55.57% |
| Indexed idle100 | -99.06% | -99.95% | -99.998% |
| Disabled fixed flush | +13.35% | +13.88% | +15.90% |
| Indexed fixed mutation | +5.92% | +62.12% | +13.89% |

All twelve indexed fixed flush, fixed combined, mixed total and idle100 gates pass; all peak RSS gates and all indexed mutation/mixed add/update gates pass. At 1M fixed flush medians 27,937 us baseline, 31,700 disabled, 531.5 indexed. At 0.1% dirty, indexed combined medians -85.44% to -92.52% at 1M; at 1% -41.21% to -55.03%. At 2.5% 1M indexed flush +5.62% to +6.70%; 10k at 10% dirty combined +8.82% to +11.83%. Disabled fixed flush fails all three sizes. C5-03 indexed vs bounded fixed flush medians +0.70%, -1.92%, +2.69%; no equivalence claim.

## Environment and cost

First benchmark launch 15:56:20, last 17:48:54 local; elapsed launch span 1h52m34s, excluding final process and analysis. 1M launch span 1h46m25s (about 94% of total). CPU2, amd-pstate-epp powersave unchanged. 1M pre-launch frequency median baseline 3.768GHz, disabled 2.526GHz, indexed 3.686GHz; these snapshots are not in-measurement frequency. Frequency and load vary; 1M pre-launch load up to 8.84. Descriptive lag-one correlations of paired percentage deltas: median -0.014, range -0.406..0.462, 43/408 absolute >=0.3. Independence/stability assumptions not established; no inferential guarantee or hardware attribution. Disabled regression pattern warrants investigation; shared capture path is a hypothesis, not a measured cause.

## Disposition

Freeze evidence and keep correctness PASS distinct from performance NOT_QUALIFIED. Do not merge, submit as upstream-ready or integrate C5 into Heartbeat. Do not repeat this full campaign merely to seek a PASS. Review code and archived pairs first; if a new candidate is justified, use a small diagnostic gate and a new prospective confirmatory protocol before replacement measurements. Preserve C4 qualified tag and all prior pins. No change to source, runner or protocol in this documentation step.
