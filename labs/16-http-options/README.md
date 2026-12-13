# Lab 16 — HTTP server options

The shared runner uses the Lab 13 async transport and one fixed worker count. Within each allocator, it compares baseline against `hsoHeadersInterning`, `hsoThreadSmooting`, `hsoThreadCpuAffinity` and `hsoNoStats` individually. Payload and connection count stay fixed. The runner checks HTTP status and body and samples actual OS thread counts and affinity masks.

From the repository root, select a clean official checkout with `MORMOT_DIR` and FPC 3.2.5 with `FPC_BIN`.

```bash
python3 scripts/benchmark-http.py --lab both --profile smoke
python3 scripts/benchmark-http.py --lab both --profile full
```

Use `--lab 16` to run the option comparisons alone. Screening selects one option per allocator for repeated comparison with its baseline. The measured differences apply to the loopback fixture and its closed-loop client.

[Method and source audit](../../docs/research/HTTP-BASE-01.md) · [Measured results](../../docs/evidence/2026-12-13-http-base-01.md) · [Progress](PROGRESS.md) · [Specification](SPEC.md) · [Italiano](README.it.md)
