# Active campaign — RESTMEMORY-01G

Updated 2026-12-12 (Europe/Rome) · Branch `feature/lab-restmemory-01` · Current gate R7D6 PASS; R7E pending.

**Resume here, not from a historical chat.** Read [AGENTS.md](AGENTS.md), this file and only the linked specifications/evidence needed for the task. This is the current-state index; dated evidence and [RESTMEMORY roadmap](docs/RESTMEMORY.md) are the historical ledger. [Italian version](PROGRESS.it.md). Never infer completion from a candidate heading. Record observed outcomes and update both progress files after each gate; preserve failed attempts.

## Established state

The campaign started to qualify TRestMemory for a possible Heartbeat monitoring persistence strategy. Labs 53A–E cover CRUD, storage lookup, scaling, snapshots and tracking; [full roadmap and contract](docs/RESTMEMORY.md), [Lab 53E](labs/53e-restmemory-tracking/README.md), [issue #3](https://github.com/slapshot/mormot2-labs/issues/3). The full RESTMEMORY roadmap (concurrent flush, SQLite baseline, group commit, bounded queue, journal/replay, daemon lifecycle, atomic snapshots, soak and Heartbeat integration) is not complete. This detour is specifically the tracking defect qualification.

| Patch | Defect or contract | Latest evidence |
|---|---|---|
| A | MainEngineAdd returns forced ID after failed INSERT; return zero on failure | [R4](docs/evidence/2026-12-11-restmemory-01g-r4.md), [R4B](docs/evidence/2026-12-11-restmemory-01g-r4b.md), 15 suites per variant, 998 assertions combined |
| B | Last deletion skipped when resident count reaches zero; safe empty traversal and defensive logging | [R5](docs/evidence/2026-12-12-restmemory-01g-r5.md), [R5B](docs/evidence/2026-12-12-restmemory-01g-r5b.md), [R5C](docs/evidence/2026-12-12-restmemory-01g-r5c.md) |
| C1 | Fail-closed retained immutable batch, exact row results, explicit generation-token resolution; never blind replay | [R6A](docs/evidence/2026-12-12-restmemory-01g-r6a.md), [R6B](docs/evidence/2026-12-12-restmemory-01g-r6b.md), [R6C](docs/evidence/2026-12-12-restmemory-01g-r6c.md), [R7A](docs/evidence/2026-12-12-restmemory-01g-r7a.md), [R7B](docs/evidence/2026-12-12-restmemory-01g-r7b.md), [R7C](docs/evidence/2026-12-12-restmemory-01g-r7c.md) |
| D | Non-unique EngineUpdate reads uninitialized modified; pass @modified to FillFrom | [R7D4](docs/evidence/2026-12-12-restmemory-01g-r7d4.md), [R7D5](docs/evidence/2026-12-12-restmemory-01g-r7d5.md), isolated D debug/release 226/226 |

C1 is a candidate API, not an accepted upstream contract. R7A 143/143 candidate checks; R7B 123/123; R7C 157/157. R7D4 744/744 corrected candidate assertions; R7D5 formal exit 0, 496/496 candidate assertions, 17/17 candidate executions, 17/17 debug heap reports zero unfreed blocks. Original failures and intercepted exceptions retained, not counted as passes. R7D6 36/36 workloads and SQL oracles completed. At 100k rows median ABD → ABC1D: insert 50.434→52.656 ms; sparse 2.557→2.922 ms; dense 77.593→80.793 ms; idle100 44.356→49.261 ms; HWM 36192→41356 KiB. See [R7D6 protocol and limits](docs/evidence/2026-12-12-restmemory-01g-r7d6.md). No disk durability, performance SLA or production readiness claim.

## Exact reproducibility profile

- Official experimental baseline: `d3eb95d0cfcc80f25f6093781800564858f46117`; earlier historical reproduction pin 18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff.
- Qualified local A ad3397bdd48e189eb127f9c6aff8e6cb40887eb8; B e69013e03f20ef53db15f508befbf07a8710b33e; AB 37b28c0a2f88a062ae572f0d40a5e4ce1740cf91; ABC1 09a975734603a54ec7379bd2933c5eb38db562f0.
- Latest exact combined pair ABD `276b2de765ceab2963494304eb76318c7d8dd7a0`, ABC1D `150a8b5d70bb199751e053aa021cc53fc5fb8c2d`; isolated D rerun `51b04758ad0a174cd8ddcfe9c2e069d54a25eb6f`. These are local commits, not upstream release pins.
- Latest executed Labs revision `152a4f9c3dc726a5da04e064de21a21fa2542a80`. Do not imply the later documentation-only commit was executed.
- FPC 3.2.5 (binary SHA256 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b); dynamic SQLite 3.54.1 alt1, library SHA256 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a. Exact source ID: 2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1. Do not confuse with another official SQLite build.
- R7D5 and R7D6 archive SHA256 and protocols in linked evidence; raw logs stay local. Framework worktrees are retained. Pass the operator's actual R7D4 directory containing mormot2-abd and mormot2-abc1d, validate exact revisions and clean sources. No absolute private paths in public docs.

## Next bounded task — R7E (NOT IMPLEMENTED / NOT RUN)

1. Read the proven scripts/qualify-restmemory-patch-b-regression.sh, scripts/build-labs.sh and scripts/test-native.sh, and the R7D5/6 preflight. Prepare a new R7E runner comparing exact ABD and ABC1D (shared D). Create isolated Labs worktrees pinned to the current branch; use eight parallel independent debug builds, per-lab cwd and FU/FE, no shared PPUs; runtime serial, binary SHA verification, exact FPC/SQLite provenance, expected native assertion counts, HeapTrc, exit codes, tar.xz + SHA256 evidence. Reuse the same 15 native suites per variant as R4B/R5B, and separately retain targeted C1/D probes. Establish exact expected counts from code before run. Do not require old automatic-retry assertions to pass under the new C1 contract; preserve them as historical reproduction. No PASS until workstation execution.
2. Consider a separate D forum report after checking current upstream and existing discussion. Draft in English BBCode with short title and exact one-line patch, independent D evidence, links, limits. Prior A/B drafts exist; publication/maintainer response not verified here. Do not post or open upstream PR without explicit authorization.
3. Review C1 API and unresolved limitations before a wider proposal: unique-field copy behavior (possible dirty history loss), reentrant callbacks, configuration changes with pending work, exceptions during capture, many-producer stress, destruction with unresolved batch, result truthfulness in other engines and memory cost. No new abstraction solely for a pattern name. No blind replay of uncertain or partially applied batch; status alone cannot prove non-application. AllApplied=False only after externally verified none applied; True only after complete verification/reconciliation. RAM retention is not durability.
4. Resume the wider RESTMEMORY roadmap only after tracking qualification decisions; document measured results in technical volume/book using references instead of duplicating raw history. Heartbeat remains on its official pin, no pilot access, deployment or production migration. Keep A/B/D independent for upstream review.

## Working method

Use repository specifications and evidence as the authoritative handoff, not repeated long chat summaries. Native TSynTestCase/TSynTests, external Python only for independent oracles/orchestration/reporting; debug separate from release. Preserve previous failures, record decisions and blockers, keep raw logs and sensitive infrastructure out of Git. No force-push, merge to dev/main, upstream changes or product dependency change without explicit approval. Current next task is R7E; this document does not authorize unrelated work.
