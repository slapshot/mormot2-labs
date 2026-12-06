# Lab 01 — OOP and ownership

Compare explicit object ownership (`TSynPersistent`, `try..finally`) with COM-style interface reference counting (`TInterfacedPersistent`). The program requires exactly two destructions. Never call `Free` on an object still owned by an interface.

Run `bash scripts/build-labs.sh 01-oop-ownership` then `./build/labs/01-oop-ownership/01-oop-ownership`. Expected: exit 0 and zero unfreed blocks with HeapTrc. This is a single-threaded experiment, not evidence for cycles or concurrent lifetime management.

[Italiano](README.it.md) · [Italian lesson](LESSON.it.md)
