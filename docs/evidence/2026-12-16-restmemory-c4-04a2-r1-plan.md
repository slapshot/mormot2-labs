# C4-04A.2-R1 — Four-way instrumentation perturbation diagnostic

Status: candidate published, NOT RUN. 16 December 2026.

## Fixed inputs

- Clean: framework 4057ba7ec219c60e0e183d0115647e35c4698cb1, no RESTMEMORY_PROFILE.
- Disabled: framework f235492eb144d52b1a9a1a51bddfa007e90c9d7d, no RESTMEMORY_PROFILE.
- Full: same f235492eb144d52b1a9a1a51bddfa007e90c9d7d with RESTMEMORY_PROFILE.
- Coarse: research/restmemory-c4-04a-coarse, e5b13570b25006798d046d8600084c134bf438b4, storage blob d5e085d92bd2bc82d9f9b769154508e68a32420d, with RESTMEMORY_PROFILE.
- Lab and toolchain identical to A2: 647ded151ef4b427d32a6b883f06b847b87bf088, FPC 3.2.5 / RTL / dynamic SQLite 3.54.1 alt1, pinned hashes.
- Runner 8dbdaa89fcf2724b70675b3e6765e0d837850bb4, blob 8a6db94ac9e91520863948591afbb4677437be1b, SHA-256 24dec230c509e25c743ae22aa4ca9fdc8f0466ec0304e7f2a7476430dd02d489.

Coarse removes nine fine-grained timing boundaries and all expected-array resize clock reads; resize requests and visit counters remain. Its discovery field now covers the entire capture body, wire_copy field covers copying, sending and validation; expected_resize_us is zero by design, not an estimate of actual zero cost. Never interpret coarse zeroed fine phases or compare its discovery field with full discovery alone. Both variants retain common capture/complete/admission boundaries. Conditional stripping restored the baseline nonempty trimmed source lines. No change to dirty tracking, ordering or recovery algorithms.

## Diagnostic matrix and evidence

Five builds (four release plus coarse debug), 65 native probes, 2,135 expected assertions, 13 debug HeapTrc checks. 100k only: one four-way warm-up plus twelve measured four-way blocks, 52 processes, 48 measured, 384 workload samples, 192 phase samples. Four Williams orders repeated three times; six position slots twice; balance is marginal, not fully crossed. All timing runs sequential, fixed logical CPU; record topology, siblings, frequency policy and per-process environment without changing governor or SMT. Colored terminal output only, raw logs uncolored.

Compare clean/disabled (source/layout control), disabled/coarse, disabled/full, coarse/full using matched median relative deltas and IQR. These are exploratory contrasts, not the A2 +/-5% qualification gate; code placement/frequency/cache effects are not independently controlled. Record storage object hashes, defined symbol sizes and relocation-aware disassembly of four hot methods (plus matching nested routines); raw diffs against clean may include symbol names, offsets and relocation changes, so must be interpreted, not equated to instruction changes. Optional separate perf stat run per variant measures whole benchmark process including fixture setup, oracle queries and other work, not per-phase CPU events. Missing perf or permissions is not a gate failure; no sudo or system settings changes. Single run per variant is exploratory only. No claim about actual CPU frequency during phases from sysfs prelaunch samples.

## Checks before publication

Original A2 archive checksum and runner blob verified in container. R1 Bash syntax and three embedded Python blocks compiled locally. Synthetic 13-block replay from original 100k A2 logs (coarse fields collapsed artificially, no new timings) yielded 384 workload samples, 192 phase samples, 384 paired deltas and 32 summary rows; deliberately corrupted coarse resize time rejected. Remote runner blob matches tested bytes. No local FPC available, so assembly extraction, native regression and timing execution pending on workstation. A2 remains NOT_QUALIFIED; no merge or baseline modification.
