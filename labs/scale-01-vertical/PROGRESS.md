# SCALE-01 — Ledger

Status: SCALE-01A candidate source committed for local qualification. NOT RUN by remote author; FPC 3.2.5 and local upstream checkout unavailable there. Base: 78ef85900d8cfc329fc6858a5ccf1e0182afb7e1. No claim of successful compilation or performance.

| Gate | State | Evidence |
|---|---|---|
| V1 source audit and HTTP composition | CANDIDATE | Lab 13 pattern, upstream reuseport and option source reviewed at 18b2c462; release RTL/SERVER build profiles; Lab 22 recovery remains open |
| V2 resident and indexed SQLite lookup | CANDIDATE | Native fixture and wire tests, serialized consistency baseline, not executed |
| V3 authoritative links and restart | PARTIAL CANDIDATE | WAL/FULL, autocommit upsert and publication, fail-closed, crash-after-ack oracle; no analytics journal or asynchronous writer queue |
| V4 benchmark | PARTIAL CANDIDATE | Optional wrk fixed-key local screening; no capacity or VM qualification |

Next: pull feature branch, run `python3 scripts/qualify-scale-01.py --profile smoke` without Codex. Review archive and fix actual build/test defects before screening or adding journal. If smoke passes, optional `--profile screen` with wrk already installed. No repeated historical campaign. Record actual SHA, assertion counts, HeapTrc, wire results and evidence. No dev/main merge.

Source references at prior qualified pin: [TFB raw](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/ex/techempower-bench/raw.pas), [IKeyValue](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.collections.pas), [TSqlDataBase / TSqlRequest](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/db/mormot.db.raw.sqlite3.pas), [HTTP request context](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.http.pas). Reused API patterns from Labs 13, 23b/23b2, 30/30B; no third-party code import.
