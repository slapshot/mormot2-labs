# EP01-A6B — Sequential repeatability

17 December 2026. TEST_VERIFIED for the supplied archive and frozen A/B scenarios. Analysis archive SHA-256 f7db8704a22032037b251fe850ad7490dd0216574ef36459bed5cd4fe0f3de80; checksum and XZ integrity verified. Labs b96819b2d5dcd12a5cd21ed894ed56f27777d6ca, official bf51968f4862d197727495dcf264783830fbb0d8, candidate cd41c08c4739c78323f93633b87a573a036bd2fc. FPC 3.2.5 Linux x86_64 DEBUG RTL SQLite dynamic.

| Lab | Runs per variant | Total assertions |
|---|---:|---:|
| 54C2 | 10 | 260 |
| 54C3 | 10 | 800 |
| 54C4 | 3 | 252 |
| 54C5 | 10 | 1200 |
| Total | 33 | 2512 |

66/66 logs and HeapTrc reports passed, 66 rows in results.tsv, eight reported executable hashes match the earlier individual qualifications. All runs report the expected assertion count, no failures or unexpected diagnostic outcomes. No executables or original ANSI/build logs in the supplied analysis archive; actual executable hashes cannot be independently recomputed here. Sequential repeatability, not concurrent stress or absence of all races. Cumulative A2–A6B: 4040 assertion executions, 78 HeapTrc gates, not distinct requirements. A6C healthy-path benchmark separate; A6D final design review pending. No patch changes or upstream submission.
