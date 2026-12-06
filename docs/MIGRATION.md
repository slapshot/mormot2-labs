# Migration status

Candidate snapshot: all 57 historical programs and their source/assets are present, plus the 3 new labs 41–43. Lab 28's systemd example was renamed. Labs 15, 16 and 22 reuse other programs: descriptions are present, historical benchmark drivers still need porting.

- 51 registered native suites.
- 9 external-integration programs: 06-http-routing, 14-multiclient, 17-http-streaming, 29b3-log-crash, 33-tls, 34-websocket-async, 36-openapi, 39-postgresql, mvc-native-http.
- External oracles: Labs 30 and 31 qualified; 38 methods added for Labs 23–23F, 38 and 40, not yet run. SQLite release drivers 23–23F restored, not run. Network, process, TLS, generation, other benchmarks and parity review remain pending.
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
