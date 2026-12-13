# Lab 15 — HTTP performance

The benchmark uses the Lab 13 controller and fake reader. It compares `THttpServer` and `THttpAsyncServer` with 1, 2, 4 and 8 workers where available. Each transport runs the same keep-alive workload with RTL and mORMot's default `fpcx64mm` server allocator. The Lab 13 and 14 wire tests cover rejected input and the full synthetic response contract.

From the repository root, with `MORMOT_DIR` pointing to a clean official checkout and `FPC_BIN` selecting FPC 3.2.5, run both labs with either profile.

```bash
python3 scripts/benchmark-http.py --lab both --profile smoke
python3 scripts/benchmark-http.py --lab both --profile full
```

Use `--lab 15` for this lab alone. The runner builds both release profiles, uses 16 connections by default and writes private CSV, JSON and logs under `build/evidence`. The client and server share the loopback host, so the results describe this closed-loop workload.

[Method and source audit](../../docs/research/HTTP-BASE-01.md) · [Measured results](../../docs/evidence/2026-12-13-http-base-01.md) · [Progress](PROGRESS.md) · [Specification](SPEC.md) · [Italiano](README.it.md)
