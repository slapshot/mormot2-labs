# Lab 42 — Ordered index

TDynArray owns no array storage; the caller owns the dynamic arrays. CreateOrderedIndex creates a sorted permutation without physically moving the original values. Validate cardinality, bijection, ordering, unchanged storage, lookup and rebuilding after mutation. No sharing between threads or guarantee of stable duplicate ordering.

Status: candidate, NOT RUN.

`bash scripts/test-algorithms.sh 42-ordered-index`

[Italiano](README.it.md)
