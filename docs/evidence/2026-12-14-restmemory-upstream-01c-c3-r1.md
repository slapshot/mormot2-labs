# RESTMEMORY-UPSTREAM-01C-C3-R1 — verified PASS

14 December 2026. [Italian summary](2026-12-14-restmemory-upstream-01c-c3-r1.it.md).

C3 changes capture only: under StorageLock, when no deletions are pending, discover the first dirty record before batch allocation, return success on a completely clean storage, and reuse the clean prefix for the Add pass. The Update pass is retained. The constructor moves under the capture lock; callback/reentrancy and lifecycle remain open review points.

Observed exit 0. Archive checksum and all 24 native executions independently checked: 598/598 existing assertions on C3 debug/release plus 21/21 edge assertions each on C2 and C3 (640 total, not 640 exclusively on C3). 13 debug HeapTrc reports show zero unfreed blocks. 300 benchmark process logs and all 15 summary rows independently recomputed. 24 measured four-way groups plus one warmup group at each size, all 24 execution-order permutations per size. Ryzen 9 6900HX, FPC 3.2.5 RTL, O2, dynamic SQLite 3.54.1 alt1 in memory. SQL oracles checked by native benchmark. CPU temperature endpoints 66.8 and 79.1 C.

| Rows | Metric | Official | C1 | C2 | C3 | C1/Official % | C2/Official % | C3/Official % | C3/C2 % |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|
|1000|Insert µs|452|469.5|474|468.5|3.230|4.842|4.530|-0.538|
|1000|Sparse µs|44|46|45.5|46.5|0|2.381|2.299|2.273|
|1000|Dense µs|695|701.5|689.5|695.5|-0.026|-1.382|-0.644|0.795|
|1000|Idle100 µs|204.5|226|205|116|10.838|0.743|-43.175|-43.382|
|1000|HWM KiB|10364|10354|10544|10384|-0.096|1.698|0.174|-1.498|
|10000|Insert µs|3218|3416|3557.5|3554|4.860|10.321|11.816|-0.450|
|10000|Sparse µs|150|162|164.5|166|10.072|11.813|12.940|-0.629|
|10000|Dense µs|6995.5|6836|6949.5|6945.5|-1.919|0.412|0.102|0.239|
|10000|Idle100 µs|2660.5|2738.5|2724|1499|3.374|2.929|-43.503|-44.722|
|10000|HWM KiB|12672|13156|13544|13240|3.853|6.880|4.482|-2.245|
|100000|Insert µs|51093|53802|53984.5|53975.5|5.375|5.685|5.793|0.107|
|100000|Sparse µs|2533.5|2966.5|3022|2894.5|17.805|21.298|16.854|-0.867|
|100000|Dense µs|78562|79655.5|79388|79603|1.452|1.137|1.357|-0.193|
|100000|Idle100 µs|48624.5|53376|50018|29264|9.749|1.279|-38.095|-41.020|
|100000|HWM KiB|36160|41166|40796|40476|13.822|12.762|11.990|-0.780|

Absolute medians and median of paired percentage changes, not ratios of absolute medians. At 100k C3/C2 IQR insert [-1.356,+0.853]%, sparse [-8.027,+3.850]%, dense [-1.555,+2.299]%, idle [-51.091,-32.389]%, HWM [-0.804,-0.713]%. Idle C3 faster than C2 in 24/24, 24/24, 23/24 groups at increasing cardinalities. HWM lower 24/24 at each size. No general improvement claim for sparse/dense/insert. No pooling with earlier sessions. HWM is process peak RSS; no crash durability, network, contention, disk or production guarantee.

## Exact provenance

- Official 80bfb37efa3dadca3d91ba789af220b55e46dc87
- C1 0b6e475c8411e7528cd336cc32c22faa8b68553d
- C2 83dcba688640c8632d0f9fa082faab9ed1ce5f8e
- C3 e2b75fd6530e1cbe865f0d740ac51875595d7bd0 (local candidate)
- Labs 512f0f37d4a5366a96896b997746f9db0e14fe46; edge source isolated export with additional probe
- Archive SHA256 dc15aac01d9060e26e02900319f96b8598f807b2e094901c4e2f0949a43a7938
- C3 storage unit SHA256 c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e
- C3 release binary SHA256 8eaca32dc220c290b547825d51118317c76b5163d8681f12f7b637d40c6d0f51

## Next gate

Freeze C3 for qualification; official full available headless regression suite on baseline and C3 with identical toolchain/profile, record unavailable external services and optional UI/script coverage, inspect per-case failures and assertions, independent official A/B/D and extended Labs, Debian 13, lifecycle/reentrancy review. Paper update with charts after full qualification. Raw logs private; no product changes or merges.