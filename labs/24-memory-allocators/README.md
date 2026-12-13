# Lab 24 — Memory workloads

[Italiano](README.it.md) · [Qualification protocol](REQUALIFICATION.md) · [Gate ledger](PROGRESS.md)

The fixture exercises raw allocation and refill, retained and windowed objects, producer-to-consumer ownership transfer, and repeated replacement of a fixed live set. The native mORMot2 suite covers checksums, accounting, object lifetimes, cross-thread destruction and drain invariants. Python controls fresh processes and independently checks the emitted accounting and Linux process footprint.

## Run locally

Set `MORMOT_DIR` to a clean official mORMot2 checkout and `FPC_BIN` to the local FPC 3.2.5. Run other builds, tests and workloads outside the campaign.

```bash
bash scripts/test-native.sh 24-memory-allocators
python3 scripts/benchmark-lab24.py --mode smoke --color always
python3 scripts/benchmark-lab24.py --mode full --color always
```

The native command uses RTL and HeapTrc, and the historical CLI still accepts `raw 1024 4` and `objects 1024 64`. Each release profile has separate executables and PPUs. Smoke checks the same pipeline at reduced scale. Full uses three replicates of each of the 16 matrix cells and adds one transfer and one 600 s churn trial each for RTL and SERVER. Both modes write private logs, maps, results and an archive with a SHA-256 sidecar under `build/evidence/`, including on controlled failures.

## Measurement contract

- Raw keeps the historical partitioning, size classes, even-ID refill and edge-byte validation. Objects own a 64-byte managed payload and validate all bytes before freeing. Counts describe explicit fixture blocks or objects. Transfer counts explicit raw blocks and records interface lifetimes separately.
- A single batch of reusable slots bounds transfer. The producer allocates the block, string and interface directly into each slot. Two mORMot2 events publish the batch and acknowledge release. The consumer validates and releases every payload. Both threads join before the owner can reclaim incomplete slots. The interface destructor records its executing thread.
- Churn holds 4,096 live raw blocks at each cycle boundary, replacing one block at a time and alternating size classes. The fixture records requested live payload bytes and validates the data on both sides of replacement. The parent records periodic active process memory and samples again after drain and one second of idle.
- The same parent-side `/proc` protocol starts and ends each release trial at explicit barriers. Sampled peaks can miss brief peaks. Kernel HWM includes startup. PSS is optional, and allocator-specific heap figures describe the accounting of the installed manager. Taken together these observations characterize this fixture's footprint. They cannot establish internal fragmentation or a general absence of leaks.
- SERVER with `FPCMM_REPORTMEMORYLEAKS` uses its own build and two controlled subprocesses. Its positive control intentionally leaves one 37-byte fixture block allocated. Debug HeapTrc and this allocator's finalization report provide separate diagnostic evidence.

The matrix and historical CLI coverage originate in the 25 November 2026 Lab 24 campaign. The current runner reuses the Lab 24 Pascal workloads and recovers the historical case definitions and external checks within this repository.
