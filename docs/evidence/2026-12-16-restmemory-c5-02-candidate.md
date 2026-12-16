# C5-02 — bounded adaptive crossover, candidate and exploratory screen

Status: candidate published, real Pascal compilation and execution NOT RUN. 16 December 2026.

## Fixed inputs
- Baseline C4-02B 4057ba7ec219c60e0e183d0115647e35c4698cb1.
- Legacy C5-01 f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7, index enabled, original cutoff.
- Bounded C5-02 abcc2ff89d44ec73b667c38a8cb06ad65ee0e552, storage blob 4255293326f424024b24244dcfb9e34266cc2ec3. Remote comparison with C5-01: one commit, one unit, +4/-2 lines.
- Lab 7a3439a74d8641a33bc0e151b490bdb64d6bc912, main blob d8ad412ea780d1ba34b783c008553f86dcfb4176.
- Runner f58c0ffab25d46be5ad638e3a663885921bef6f3, blob 457d3cb7263f81e2a3f811e86cf4a68399f0ea80, SHA-256 f605c79dd1c96b586d75978a70f878bfc56f0ef34e9116c7429e3d1a88f4910c.
- Analyzer c47d3f4fb6c8d13ac9f61ccaa9f4d674e6e48964, blob 3961ad55a62c2624e9e25a1f7e2a1dbacd77b283, SHA-256 788ae3a139503b8549eb60347bbb9152c819266e48449c8beaf0a7271d3d930c.
- Selection 5c202bc2b370be4d79513a79a24c3d2fe7e59f87, blob f0efb5d276d3f842179c5e60b7f5cd20d3c9ac5d, SHA-256 db82849bcc8659772a20ece47e8dbd22da6554788b0550a1694c69353609c336.
- Same FPC/SQLite/static dependency pins, fixed CPU, no governor or SMT changes.

## Policy and correctness
Replace registration cutoff max(64,floor(N/8)) with min(16384,max(64,floor(N/20))). Fallback is selected on the next registration beyond the cutoff, not when equality is reached. Counts are registrations and can include duplicate/stale IDs; N is the resident count when registering, not a constant in a changing table. The absolute limit bounds registered work, not allocated bytes. No change to sparse capture, recovery, sorting or mutation logic. Opt-in remains unchanged.

Add native exact snapshot byte comparison between scan and indexed modes of the same candidate, using intentional pre-SQL rejection and explicit verified replay for three epochs: mixed sparse (repeated updates, earlier-slot deletion, ID reuse and out-of-order forced IDs), dense fallback, and delete-only. Exact bytes and order, replay and SQL checks required. Additional 2,000-row boundary regression for bounded policy: 100 registrations remain indexed, 101st selects scan, successful flush resets and sparse resumes. C5-01 also runs differential test (not bounded-specific boundary). Existing suites: five groups of 13 native probes, 2,135 expected prior assertions; three augmented C5-index and two crossover-specific runs, exact new assertion counts recorded at runtime. 17 expected clean HeapTrc reports including two debug oracle workloads. This is not exhaustive wire equivalence, allocation-failure injection or completed mutation-path audit. In particular arbitrary raw mask writes while enabled, callbacks mutating source during capture, unique-field resident replacement, load/reconfiguration and default-mode overhead still require final compatibility review. No upstream or production claim.

## Matrix
100k default; RESTMEMORY_LARGE=1 includes 100k and 1M together, guarded by existing memory/address-space limits. Three uninstrumented versions, six measured matched blocks per cardinality plus one warm-up, all six order permutations once, two process types (realistic and fixed/mixed) per treatment. 84 processes for both sizes, 72 measured. 18 realistic workloads: random, clustered, alternating at 0.1%, 1%, 2.5%, 5%, 10%, 50%; fixed K=100, idle100 and mixed Add/Update/Delete/Flush unchanged. Six rotations, not fully crossed with all 18 scenarios. Same seeds and order within block, no comparison of unmatched previous-campaign times. Independent exact SQL-state oracle, deterministic selection replay and exact pending count/fallback expectations. For both sizes expect 2232 metric observations and paired contrasts each, 372 summary groups, 36 RSS records and 792 state records. Disabled C5-02 runs native correctness probes, not a timing control in this matrix.

## Predeclared exploratory screen (not final statistical qualification)
- 1M random 10%: bounded paired median flush and mutation+flush each <=+5% vs C4-02B; improve both vs C5-01.
- Both cardinalities at 0.1% and 1% in all three distributions: preserve substantial benefits, target paired median flush reductions at least 75% and 40%, respectively, vs C4-02B; evaluate combined cost separately (targets 60% and 30%).
- 1M fixed-K flush target >=95% reduction vs baseline; mixed total >=40%.
- 50% dirty combined target no >5% median regression vs baseline. Whole-process peak RSS paired median target <=+5%; report raw samples and absolute medians.
- Examine 2.5% and 5% trade-offs and IQRs before choosing policy. Six pairs are exploratory and cannot prove equivalence, production readiness or p99. These screens are engineering targets, evaluated after collection, not an automatic runner exit gate. A failed screen motivates review, not silent threshold selection. A subsequent final confirmatory campaign must use separately pre-registered budgets and independent samples.

## Local validation
Local exact reconstruction from verified C5-01 runner and parsers matched all three remote Git blobs. bash -n, four embedded Python blocks ast.parse, both Python modules py_compile PASS. Full synthetic 100k/1M matrix generated expected 2232 observations/contrasts, 372 groups, 36 RSS, 792 states; corrupted pending count rejected. Synthetic logs are not Pascal results. FPC is not available in container; native compilation and actual execution await workstation. No changes to C5-01, frozen baselines, tags or merges.
