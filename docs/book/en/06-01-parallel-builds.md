# 6.1 — Parallel builds: from latency to throughput

[Italiano](../it/06-01-parallel-builds.md) · [Evidence and reproduction](../../evidence/2026-12-09-upstream.md)

## The engineering problem

A collection of independent programs shares a compiler and read-only source dependencies, but each program produces its own executable and compiled units. A sequential loop leaves most CPU capacity unused. Rather than modify the compiler or application, change the orchestration: model each compilation as a job, schedule at most P concurrent jobs, collect outcomes, and retain an authoritative build report. Independence is a prerequisite, not a consequence of parallelism. A dependency graph with generated shared inputs needs topological ordering or an explicit barrier.

## Design and invariants

The coordinator discovers the lab programs, captures the actual official mORMot2 revision and compiler, validates inputs and owns the build matrix. A worker runs a compiler subprocess through the existing build adapter. It owns a temporary working directory and a distinct output directory. The coordinator receives immutable result records containing job identity, wall duration, exit status and log path. No shared writable compiled-unit cache is assumed. The coordinator waits for all admitted jobs before starting another configuration. Its exclusive lock covers other instances of this runner, not unrelated tools. No failed build is counted as a pass; a missing executable also fails.

```text
Coordinator -> bounded worker pool -> existing build adapter -> compiler process
           <- result / exit code / elapsed time / log --------------------|
Coordinator -> aggregate report (JSON + console)
```

The Python standard library is sufficient: ThreadPoolExecutor schedules subprocess.run calls, perf_counter measures elapsed time and tempfile isolates linker temporary files. Python threads coordinate external CPU-intensive processes; the interpreter lock is not a serialization constraint on the compiler processes. This is a work-conserving pool, not one process per fixed batch. The implementation is specific to the repository's build adapter and Linux flock; adapting another project requires verifying its input/output isolation, commands and dependencies.

## Measurement

For N independent jobs define makespan T(P) as the wall time to finish the set with P workers. Speedup S(P)=T(1)/T(P), efficiency E(P)=S(P)/P. A job may take longer under contention while total throughput N/T(P) improves. Do not sum worker durations to measure makespan.

Measured on a Ryzen 9 6900HX, 8 physical cores/16 logical CPUs, 61 full debug builds per configuration:

| P | T(P), s | S(P) | E(P) |
|---:|---:|---:|---:|
| 1 | 417.55 | 1.00 | 100% |
| 4 | 124.46 | 3.35 | 83.9% |
| 8 | 75.81 | 5.51 | 68.9% |
| 12 | 65.27 | 6.40 | 53.3% |

At 12 workers the wall time fell by 84.37%. The marginal saving from 8 to 12 was only 10.54 s. Shared caches, memory bandwidth, I/O, SMT and power/thermal limits are plausible contributors; the measurements do not identify their individual costs. Amdahl's law explains limits from serial work in a fixed workload, but this experiment also includes resource contention and unequal jobs; fitting a serial fraction alone would not establish causality.

## Run and interpret

From the repository root, set MORMOT_DIR to a clean official checkout with the required non-SQLite objects and FPC_BIN to FPC 3.2.5. Dynamic SQLite is the default. Record actual framework revision; no legacy pin is mandatory.

```bash
python3 scripts/benchmark-build.py --jobs 4 --color always
LAB_SKIP_BUILD=1 bash scripts/test-native.sh
LAB_SKIP_BUILD=1 bash scripts/test-external.sh
```

Use a one-worker baseline and a range of worker counts for measurement; for example on a suitably cooled host, --jobs 1 4 8 12 --repeat 2. Each phase rebuilds every program, deletes its generated unit directory and executable, and writes private logs and results.json. Repeats alternate configuration order; report median and inspect spread in the JSON. Do not run simultaneously with other builds/tests. Keep runtime performance benchmarks isolated. The script does not check temperature, implement adaptive scheduling, or prove runtime correctness.

The reported experiment used one repetition per worker count, fixed order, uncontrolled cache/thermal state. Temperature snapshots were approximately 79 C at four workers and 92 C at eight/twelve. Four workers is the conservative operational recommendation on the measured host. Do not stress hardware merely to improve a benchmark. Post-parallel runtime regression, independent replication and resource profiling are distinct gates.

## Exercises

1. Explain why 12 workers do not imply 12x speedup, and why worker latency can rise.
2. Identify shared writable files in a different build system before parallelizing it.
3. Compare wall time and sum of job durations. Use an intentional failure to verify exit propagation and diagnostics.
4. Design a temperature-aware admission policy with hysteresis and bounded memory; keep it separate from measurement of fixed worker counts. This is a proposal, not an implemented feature.

Source: [benchmark-build.py](../../../scripts/benchmark-build.py); [revision-specific evidence](../../evidence/2026-12-09-upstream.md).
