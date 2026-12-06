# Laboratory index

[Italiano](README.it.md)

Historical source imports are not yet independently qualified. Candidate source is NOT RUN. Only experiments already present in this repository are linked.

| Lab | Topic |
| --- | --- |
| 01 | [oop ownership](01-oop-ownership/README.md) |
| 02 | [rtti json](02-rtti-json/README.md) |
| 03 | [orm sqlite](03-orm-sqlite/README.md) |
| 04 | [uuid identities](04-uuid-identities/README.md) |
| 05 | [transactions](05-transactions/README.md) |
| 06 | [http routing](06-http-routing/README.md) |
| 07 | [agent contracts](07-agent-contracts/README.md) |
| 08 | [performance](08-performance/README.md) |
| 30 | [data collections](30-data-collections/README.md) |
| 30b | [resident identity](30b-resident-identity/README.md) |
| 30c | [unicode](30c-unicode/README.md) |
| 31 | [compression](31-compression/README.md) |
| 41 | [search sort](41-search-sort/README.md) |
| 42 | [ordered index](42-ordered-index/README.md) |
| 43 | [priority queue](43-priority-queue/README.md) |

## Local validation

Set MORMOT_DIR and FPC_BIN to the pinned toolchain. Build individual labs using `bash scripts/build-labs.sh <directory>`. For 30 and 31, build debug then run `python3 -m unittest discover -s labs/tests -p 'test_lab*.py' -v` (both binaries required). For release benchmark smoke tests: `python3 scripts/benchmark-lab30.py --smoke` and `python3 scripts/benchmark-lab31.py --smoke`. These runners have not yet been executed in this standalone repository. For Labs 41–43 run `bash scripts/test-algorithms.sh`.

Keep the historical numbers; pending imports are not renumbered. See the [roadmap](../docs/ROADMAP.md).
