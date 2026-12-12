# RESTMEMORY-01G-R7E — extended debug regression protocol

R7E compares retained ABD `276b2de765ceab2963494304eb76318c7d8dd7a0` and ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`. Both contain D. The two variants use detached Labs worktrees at the same `feature/lab-restmemory-01` commit. A private local Labs clone owns their Git metadata. The framework worktrees are inputs. [R5B suite selection](2026-12-12-restmemory-01g-r5b.md) · [R7D5 preflight and independent D qualification](2026-12-12-restmemory-01g-r7d5.md) · [R7D6 exact pair](2026-12-12-restmemory-01g-r7d6.md).

Pass the existing directory containing `mormot2-abd` and `mormot2-abc1d`. Preflight verifies the exact revisions and parents, source cleanliness, FPC 3.2.5 launcher and x86_64 compiler hashes, and the dynamically resolved SQLite 3.54.1 alt1 source ID and library hash. The runner records the branch commit and hashes of the orchestration scripts independently. Preflight alone writes evidence and returns gate exit 2.

```sh
python3 scripts/qualify-restmemory-r7e.py --preflight-only "$R7D4_DIR"
```

Run the full gate only once the workstation is clear of other compilation and benchmarking for the duration. The local process check covers visible processes. A sandbox may see only its own PID namespace. From the Labs branch use the same parent directory and confirm the workstation state when launching.

```sh
python3 scripts/qualify-restmemory-r7e.py --host-idle-confirmed "$R7D4_DIR"
```

The build runner compiles 15 labs per variant with eight workers, private compiler working directories, separate `-FU` and `-FE` outputs, `-O1 -g -gl -gh` and the RTL allocator. Native binaries run serially in fresh private directories with synthetic fixtures. Each run verifies the build hash against the executable copy before and after execution. Lab 53E reports and checks SQLite version and source ID at runtime. The other suites inherit the preflighted dynamic loader environment. A gate pass requires exact assertion counts, successful native completion, zero failing assertions and cases, zero unfreed HeapTrc blocks, verified binaries and zero exits. The private evidence includes per-build and native logs, exit codes, hashes, expected and observed matrices, phase timings and the tar.xz checksum. Timings describe this debug gate.

| Registered suite | Successful native path | Assertions per variant |
|---|---|---:|
| 03 ORM SQLite | Add, retrieve and payload | 3 |
| 05 Transactions | Two insert checks, two rollback checks, four commit checks | 8 |
| 12 SQLite persistence | Four cases with 5 + 3 + 2 + 1 checks | 11 |
| 23 SQLite ORM | Six modes × three checks, three rollback checks | 21 |
| 23B2 Cache consistency | Nine scenarios × two settings, one cleanup check each | 18 |
| 23C Single writer | Nine queue checks, three rollback checks | 12 |
| 23C2 Timed batch | Two modes × (eight backlog checks + final status), three rollback checks | 21 |
| 23D Populated database | Three mutations × three modes × three checks | 27 |
| 23E Relational queries | Five queries × two checks, one cleanup check | 11 |
| 23F Backup recovery | Six restore checks, one owned restored file removal, one directory cleanup | 8 |
| 53A CRUD | Eleven CRUD checks, three ownership checks | 14 |
| 53B Storage | Seven lookup checks, six field-search checks | 13 |
| 53C Scale | Two aggregate checks and three checks × 100 rows | 302 |
| 53D Snapshot | Nine buffer checks, two file cases × five checks | 19 |
| 53E Tracking control | Nine ordinary flush checks, two direct tracking checks | 11 |
| **Total** | **15 suites per variant** | **499** |

| Probe group | Scope | Case counts | Total |
|---|---|---|---:|
| D | Each of ABD and ABC1D | `mask-diagnostic` 30 + 21 + 33, `mask-direct` 6 + 6, `engine-mask` 12 + 5 | 113 per variant |
| C1 | ABC1D only | `c1-blocked` 8 + 8 + 5, `c1-resolve` 14 + 10 + 9, `c1-concurrent` 17 + 24 + 17, `c1-capture` 17 + 17 | 146 |
| **Full gate** | **40 executions** | **30 ordinary, 6 D, 4 C1** | **1,370** |

Keep the historical `issue3-failure` and `retry-mixed` probes for reproducing the earlier automatic-retry contract. The C1 probes require an explicit resolution token. A caller may use `AllApplied=False` after externally verifying zero effects or `True` after complete verification or reconciliation. Failed status and partial results leave application uncertain.

Use the independent A, B and D reproductions in maintainer reports. R7E compares the combined candidates and complements those qualifications. Keep C1 as an API discussion with open questions about unique-field copies and dirty history, reentrant callbacks, configuration changes while work is pending, capture exceptions beyond the injected cases, many producers, destruction with unresolved work, result truthfulness in other engines, and memory cost. Unresolved data is held in RAM. [A evidence](2026-12-11-restmemory-01g-r4.md) · [B evidence](2026-12-12-restmemory-01g-r5.md) · [Independent D draft](2026-12-12-restmemory-patch-d-forum-draft.md).

## Workstation preflight — 2026-12-12 14:09 +01:00

**Full gate NOT RUN.** The 0.384 s preflight verified Labs `01584317ba1a21e6f808b25120599ac186b039fb` and the candidate revisions and toolchain described above. A separate setup validation created both clean detached Labs worktrees at that revision. The planned 1,370 assertions were cross-checked against the retained R5B and R7D5 counts. The parser rejected missing, duplicate and inconsistent summaries using retained log text. Build wall time, runtime wall time, native assertions and HeapTrc results are pending.

Private preflight archive `RESTMEMORY-01G-R7E-20261212-140937-bcxsqesp.tar.xz`, independently verified SHA256 `56a5959858592d94e197da62102bd439472b584023a0837503af3b6549615322`, gate exit 2. The sandbox process list cannot verify that the other workstation session is idle. Host idle confirmation is pending.

## Runtime — 2026-12-12 14:27 +01:00 — formal PASS

Final archive `RESTMEMORY-01G-R7E-20261212-142702-xkefnsf7.tar.xz`. SHA256 independently recomputed and matched `a28d723742087944444ecf8b8a537bb534359ff82beda8b3162a6128bc440932`. Gate exit 0. Both build drivers exit 0; 30/30 builds, 40/40 native executions, 1370/1370 assertions. All 40 native summary logs independently checked; all 40 HeapTrc reports show zero unfreed blocks. Ordinary ABD and ABC1D 499 each; D probes 113 each; C1 probes 146 on ABC1D only. Eight independent compile workers, serial runtime, debug O1/g/gl/gh RTL. Build wall: 24.409 + 24.999 = 49.408 s; runtime 2.240 + 2.606 = 4.846 s; total before archive 55.331 s. Twelve Lab 53E executions verify SQLite source ID explicitly; 28 rely on preflight. Six legacy console runs use the TSynTests success summary, without an independent cases_failed marker. Orchestrator Git blobs at ca4125c match the archived sources; this is not an execution of that later commit.

- Labs source: `01584317ba1a21e6f808b25120599ac186b039fb`
- ABD: `276b2de765ceab2963494304eb76318c7d8dd7a0`; ABC1D: `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`.
- FPC 3.2.5 SHA256 `1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b`; ppcx64 SHA256 `cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13`.
- SQLite dynamic 3.54.1 alt1 SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`.
- Source ID: `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`.
- `qualify-restmemory-r7e.py` SHA256 `a24866e65a61ea2999019172c8f39c373e53728589755cd5ab3802362459a011`.
- `benchmark-build.py` SHA256 `64ed0cace28378b09f20649dbd2c9231c918c67858ed72be1bdadb142e5998d4`.

### Attempt history

All six archive checksums independently matched their sidecars. Archive names use prefix RESTMEMORY-01G-R7E-20261212- and suffix .tar.xz. Raw evidence stays private.

| Archive suffix | Exit | SHA256 | Outcome |
|---|---:|---|---|
| 140937-bcxsqesp | 2 | `56a5959858592d94e197da62102bd439472b584023a0837503af3b6549615322` | Preflight only |
| 141552-bq_jcjdc | 1 | `e5d4f0ad5b32cb17d8d79775d8becd8e4efce30dd8760d8894ce6fee6395b1e3` | Incomplete build provenance; Python name shadowing |
| 141913-984czdam | 1 | `63ac317506fcae0b5dfd9bcedde9a70a3f21a68ed579dc6e5a7b409e8552e1f2` | Process guard interrupted after builds; PID identity not established |
| 142147-292zmi40 | 1 | `581271b111bda786e148afadc301c5a6a94223762f0ff9b61f732c8e1b8c6d1c` | 38/40 accepted; legacy Lab 12 summary rejected |
| 142315-jwthxdh3 | 1 | `5c8c452ef323e174922bac9f5445300f65cc63ce3e3ae125b9a1866df0cf33ed` | 38/40 accepted; same legacy summary issue |
| 142702-xkefnsf7 | 0 | `a28d723742087944444ecf8b8a537bb534359ff82beda8b3162a6128bc440932` | 40/40 PASS |

Process isolation is best-effort; the process guard was narrowed to script invocations, not arbitrary arguments, without proving the old PID was a false positive. Lab 12 legacy summary support and build-name shadowing fixes are orchestration changes, not Pascal test or framework changes. No production readiness, disk durability or performance SLA. Next: independent A/B/D upstream reports; C1 remains a separate API discussion. No upstream submission without owner approval.
