# Migration status

Historical import snapshot: all 57 historical programs and their source/assets are present, plus the 3 new labs 41–43. Lab 28's systemd example was renamed. Labs 15, 16 and 22 reuse other programs: descriptions are present, historical benchmark drivers still need porting.

- Historical 51 registered native suites; now 52 with Lab 44.
- 9 external-integration programs: 06-http-routing, 14-multiclient, 17-http-streaming, 29b3-log-crash, 33-tls, 34-websocket-async, 36-openapi, 39-postgresql, mvc-native-http.
- External oracles: 67/67 PASS at [Gate 02](evidence/2026-12-06-gate02.md). Another 41 candidate methods added for Labs 25–28, 29B3, 33–37 (108 total). Historical candidate scope; superseded by 109 external tests passing on 9 December. Node >=22.6, OpenSSL and FPC for OpenAPI generation. Other historical harnesses, benchmarks and parity review remain pending.
- Concise bilingual documentation; full historical lessons and evidence are not published. No raw logs or private Git history imported.
- Historical qualification: 60 builds, 51 suites, 18,926 assertions and 9 external tests PASS at the revision recorded in the [evidence](evidence/2026-12-06-standalone.md). Later additions are candidates.
- Repository-wide license still to be selected before granting reuse rights.

Prepared local commands (run after candidate review):

```bash
bash scripts/build-all.sh
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

The third command covers migrated oracles, not all historical external tests. Never publish build/, logs or dumps.

## Restored benchmark drivers

Labs 17, 23, 23B, 23C, 23C2, 23D, 23E, 23F and Lab 14 stress join the existing 30 and 31 drivers. Candidates, NOT RUN. Release measurements require a clean checkout, recorded toolchain, local build directory and verified oracles. Do not publish raw metadata.

## Book project

[Contents and sample chapter](book/README.md). Only selected editorial material without private infrastructure details or evidence. The full edition remains separate.

## 9 December 2026 — official upstream

[Qualification and build timing](evidence/2026-12-09-upstream.md): 61 programs, full automated gate reported PASS, 109 external tests, desktop build/dependency guard and browser push smoke. The standalone repository uses official mORMot2 and dynamic SQLite by default; optional revision enforcement and historical static mode remain. Parallel compilation verified; post-parallel regression and second-site qualification pending. Historical parity, license and GUI lifecycle remain open. No raw evidence imported.
