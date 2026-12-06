# Lab 43 — Priority queue

TMinHeap is the sole owner of a bounded integer array. TryPeek/TryPop return false on empty; TryPush fails without mutation when full. Test duplicates, ordered drain, capacity and interleaving against a linear oracle. No synchronization, cancellation, deadline semantics or stable equal priorities. Original reference implementation, not copied from Bucknall. It does not replace TPendingTaskList; next compare a bounded sorted array under equivalent semantics.

Status: candidate, NOT RUN.

`bash scripts/test-algorithms.sh 43-priority-queue`

[Italiano](README.it.md)
