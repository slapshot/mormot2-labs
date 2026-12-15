# RESTMEMORY-C4-01A — verified PASS (structural comparison)

15 December 2026. C4-01A passes its bounded native and benchmark gate. This is not completion of the full C4-01 lifecycle qualification or an algorithmic optimization.

## Verification

The supplied private archive SHA-256 is `e1d2858fd8a6aae7991c9cf1e223e1fa2aff6d6d5d2209cadc1a9f8017d1d00b`; independently matched its checksum. Archived runner matches the delivered runner byte-for-byte (SHA-256 `b4a4aa05a56347e6ae5284605b31c41bf82bb5b78d1b98b5d146c7c5c74a4b4a`). Observed exit 0. All 44 native console summaries, SQLite source IDs, 22 debug HeapTrc logs, 150 benchmark logs and alternating execution order independently checked; all 15 reported aggregate rows independently recomputed.

| Variant | Debug assertions | Release assertions | Debug HeapTrc zero-block reports |
|---|---:|---:|---:|
| C3 | 299/299 | 299/299 | 11/11 |
| C4 | 299/299 | 299/299 | 11/11 |
| Total | 598/598 | 598/598 | 22/22 |

Four successful independent builds, 73 warnings and 110 notes each (counts, not proof of identical diagnostics). Existing probes cover ordinary tracking, direct and engine masks, blocked/uncertain batches, verified resolution, concurrent mutation and overlapping flush, capture rejection/exception, final deletion and delete logging. No historical 21-assertion C3 edge export in this run.

## Same-session paired benchmark

At each size 24 measured pairs (12 C3-first and 12 C4-first) plus one warmup pair, fresh processes, SQLite in memory. Ryzen 9 6900HX, FPC 3.2.5 RTL, O2, dynamic SQLite 3.54.1 alt1. CPU Tctl endpoints 65.6 and 77.0 C. Absolute medians, and median of pair-wise percentage changes, not ratios of absolute medians. Negative is lower. Inclusive quartiles of paired changes.

| Rows | Metric | C3 median | C4 median | Paired % | Q1 % | Q3 % |
|---:|---|---:|---:|---:|---:|---:|
|1000|Insert µs|473|478.5|0.548|-11.632|3.844|
|1000|Sparse µs|46|44|-2.128|-8.987|2.326|
|1000|Dense µs|698|695.5|0.586|-2.506|3.241|
|1000|Idle100 µs|118.5|117|-0.413|-4.370|0.870|
|1000|HWM KiB|10452|10450|-0.019|-0.124|0.144|
|10000|Insert µs|3585|3577.5|0.667|-5.072|3.279|
|10000|Sparse µs|163.5|158|-1.707|-6.888|1.967|
|10000|Dense µs|6947.5|6937|-0.179|-3.114|1.355|
|10000|Idle100 µs|1498.5|1486.5|-1.272|-2.851|-0.453|
|10000|HWM KiB|13262|13222|-0.258|-0.730|0.030|
|100000|Insert µs|53015.5|53080.5|-0.084|-1.452|1.419|
|100000|Sparse µs|2966|2996|-0.287|-5.536|4.685|
|100000|Dense µs|77122.5|77343|-0.005|-0.594|1.418|
|100000|Idle100 µs|27503|27244.5|-0.696|-8.246|4.792|
|100000|HWM KiB|40544|40544|0.000|-0.064|0.020|

All five IQRs at 100k include zero; 10k idle favors C4 in 18/24 pairs but not a general speedup. No systematic regression observed in this session; no predefined noninferiority margin, statistical equivalence or production claim. HWM is process peak RSS; no lock-time, allocation, write-cost, network, contention or durability performance measurement. Do not pool sessions.

## Provenance

- C3 `e2b75fd6530e1cbe865f0d740ac51875595d7bd0`
- C4 `724ad6d540561ebf7f5136f9fc1cbd7041fd6a07`
- Executed Labs `512f0f37d4a5366a96896b997746f9db0e14fe46`
- Runner revision `2d903989e6617b4e4db5bb6842aa2d8228cf3eda`
- Storage SHA-256 C3 `c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e`, C4 `54d597d724997b931d936f3e9a94451f44fd74fbdda0160344a899ac27a3df94`
- C3 release SHA-256 `8eaca32dc220c290b547825d51118317c76b5163d8681f12f7b637d40c6d0f51`, identical to historical C3-R1 qualified release binary; C4 release `b98f0f91f1f4f8b8021672541eb2d904f136999524dcdbf0dd54dd02ba4419d6`.
- C3 debug `c6b3212d0d6dc270aa74643f9ae39d469b4b7beaf63da2c1aa90057771dca702`; C4 debug `defe2b63f4536ab90edbda9b502a67ed74e1e1c1b4a088aa046c09a7bb2e0ec4`.
- FPC launcher `1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b`, ppcx64 `cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13`, SQLite `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`: all SHA-256 pins matched in run. Source ID `2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`.
- Shared static dependency SHA-256: sha512-x64sse4.o `4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592`; crc32c64.o `62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3`; libdeflatepas.a `195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5`. Historical static pin comparison remains pending; matching C3 release binary is strong corroboration. Binary bytes not included in archive; binary checksums and rechecks are recorded in logs.

## Next bounded gate C4-01B (planned, not implemented)

Keep C3 and C4-01 unchanged. Recover and hash-check private C3-R1 evidence (archive SHA-256 `dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938`), locate original edge probe/runner, preserve its original coverage. Add focused native cases for dirty position (first/middle/last), clean prefix, consecutive/sparse/dense and mixed operation ordering; verify exact SQLite effects, no empty send, callback reentrancy, configuration rejection while running or unresolved, send exception/finalization, supported lifetime/ownership. Do not destroy a live object concurrently absent an explicit supported contract; document unsupported scenarios. Run same edge/lifecycle probes against both C3 and C4; review available headless official regressions for C4 and separate lock/write-cost instrumentation from release timing. Only then consider closing C4-01 and beginning one hypothesis per C4-02 commit. Raw logs remain private. No framework change, upstream push, product integration or merge.
