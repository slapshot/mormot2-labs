# Lab 53C / RESTMEMORY-01C — Sequential scaling baseline

[Italiano](README.it.md) · [Campaign](../../docs/RESTMEMORY.md)

Candidate, NOT RUN. Native 100-row exact oracle; release workload for 1k/10k/100k rows. Measures end-to-end ORM Add (includes entity allocation and payload creation), reverse ID retrieval (includes exact-field validation) and Linux RSS/HWM; no disk commit, no concurrency, no isolated lock latency. No extrapolation above intended capacity.

```bash
bash scripts/test-native.sh 53c-restmemory-benchmark
LAB_BUILD_PROFILE=benchmark bash scripts/build-labs.sh 53c-restmemory-benchmark
for n in 1000 10000 100000; do
  for rep in 1 2 3; do
    timeout 180 build/benchmarks/53c-restmemory-benchmark/53c-restmemory-benchmark bench "$n"
  done
done
```

Record samples rather than selecting the best. Later compare identical payloads with SQLite and group commit. This is a sequential starting point, not the complete 01C campaign.
