# Engineering Software with Free Pascal and mORMot2

## Architecture, Object Pascal and high-performance systems

An independent, unofficial book project. Not an API catalog: start from engineering problems, compare alternatives, explain mechanisms and contracts, and verify properties with reproducible experiments.

[Italiano](README.it.md) · [Sample chapter](en/04-01-collections-and-ownership.md)

## Provisional contents

### I. Foundations of software engineering

Object Pascal, contracts, ownership, SOLID, GRASP, composition and modular architecture. Related laboratories: 01, 07, 10, unit-boundaries.

### II. Domain and application design

Aggregates, DTOs, dependency inversion, adapters and test doubles. Related laboratories: 02, 11, 12, extensibility-contracts.

### III. Persistence

ORM, identity, transaction boundaries, consistency, backup and unit of work. Related laboratories: 03–05, 23–23F, 24B, 38, 39.

### IV. Algorithms, memory and performance

Collections, hashing, search, sorting, priority queues, cache locality, allocators and measurement. Related laboratories: 08, 21, 22, 24, 30–32, 41–52.

### V. Communication and native web

HTTP, REST, SOA, MVC, Mustache, independent clients and streaming. Related laboratories: 06, 09, 13–17, 25, 26, MVC labs, 34, 36.

### VI. Concurrency and reliability

Thread pools, bounded queues, timers, backpressure, retries and recovery. [Case study: parallel builds](en/06-01-parallel-builds.md). Related laboratories: 18–20, 23C, 23C2, 37, 47–48.

### VII. Security and operations

Authentication, cryptography, TLS, logging, metrics and lifecycle. Related laboratories: 27–29C, 32, 33, 40.

### VIII. Putting the pieces together

A fictional monitoring service; architecture, independent verification and deployment trade-offs. Related laboratories: New synthetic case study; not a private product.

## Editorial status

The sample chapter and the [parallel build case study](en/06-01-parallel-builds.md) are public; the contents list is a plan, not completed chapters. The full manuscript is not distributed here. Editorial edition, text and code licenses, and potential commercial publication require explicit decisions. Do not reproduce third-party books or documentation without rights.

Method: problem, invariants, architecture, source and recorded revision, positive/negative tests, measurement, limitations, exercises and references. No raw logs or private infrastructure data. Measurements must refer to the revision actually verified, not a source import.

Current exercises use a clean official mORMot2 checkout and dynamic SQLite; record actual revisions rather than require an old pin. Historical evidence retains its original toolchain.

## Advanced research (planned)

[HTTP-BASE-01](../../labs/15-http-benchmark/SPEC.md) recovers Lab 15/16 benchmarks before [SCALE-01/02](../research/SCALE-00.md). Future topics: HTTP tuning, allocator comparisons, vertical scaling, load balancing, ORM replication, consistency and durability. No measurements yet; advanced volume is a possible separate editorial project, not a published book. Keep fundamental chapters distinct.
