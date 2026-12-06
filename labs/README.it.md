# Indice dei laboratori

[English](README.md)

I sorgenti storici importati devono ancora essere qualificati nel repository autonomo; i nuovi candidati non sono stati eseguiti.

- [Lab 01 — oop ownership](01-oop-ownership/README.it.md)
- [Lab 02 — rtti json](02-rtti-json/README.it.md)
- [Lab 03 — orm sqlite](03-orm-sqlite/README.it.md)
- [Lab 04 — uuid identities](04-uuid-identities/README.it.md)
- [Lab 05 — transactions](05-transactions/README.it.md)
- [Lab 06 — http routing](06-http-routing/README.it.md)
- [Lab 07 — agent contracts](07-agent-contracts/README.it.md)
- [Lab 08 — performance](08-performance/README.it.md)
- [Lab 30 — data collections](30-data-collections/README.it.md)
- [Lab 30b — resident identity](30b-resident-identity/README.it.md)
- [Lab 30c — unicode](30c-unicode/README.it.md)
- [Lab 31 — compression](31-compression/README.it.md)
- [Lab 41 — search sort](41-search-sort/README.it.md)
- [Lab 42 — ordered index](42-ordered-index/README.it.md)
- [Lab 43 — priority queue](43-priority-queue/README.it.md)

Impostare MORMOT_DIR e FPC_BIN. Build singolo lab: `bash scripts/build-labs.sh <directory>`. Per 30 e 31 compilare entrambi i binari debug, poi `python3 -m unittest discover -s labs/tests -p 'test_lab*.py' -v`. Benchmark smoke: `python3 scripts/benchmark-lab30.py --smoke` e `python3 scripts/benchmark-lab31.py --smoke`. Lab 41–43: `bash scripts/test-algorithms.sh`. Runner non ancora eseguiti nel repository autonomo.

[Roadmap](../docs/ROADMAP.it.md).
