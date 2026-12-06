# Migration status

Candidate snapshot: all 57 historical programs and their source/assets are present, plus the 3 new labs 41–43. Lab 28's systemd example was renamed. Labs 15, 16 and 22 reuse other programs: descriptions are present, historical benchmark drivers still need porting.

- 51 registered native suites.
- 9 external-integration programs: 06-http-routing, 14-multiclient, 17-http-streaming, 29b3-log-crash, 33-tls, 34-websocket-async, 36-openapi, 39-postgresql, mvc-native-http.
- Python oracles currently ported: Labs 30 and 31; other network, process, database, TLS, generation and benchmark harnesses require adaptation. Full historical regression parity is not established.
- Concise bilingual documentation; full historical lessons and evidence are not published. No raw logs or private Git history imported.
- Qualification: NOT RUN. No assertions or benchmarks are claimed to pass.
- Repository-wide license still to be selected before granting reuse rights.

Prepared local commands (run after candidate review):

```bash
bash scripts/build-all.sh
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

The third command covers only migrated oracles, not all historical external tests. Never publish build/, logs or dumps.
