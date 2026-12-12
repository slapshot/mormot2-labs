# R7B — C1 concurrent mutation and repeated rejection (NOT RUN)

Reuse exact R7A candidate 09a975734603a54ec7379bd2933c5eb38db562f0 and AB parent 37b28c0a2f88a062ae572f0d40a5e4ce1740cf91. One new isolated Labs checkout, no framework modifications. Native TThread performs flush; destination subclass pauses at entry to EngineBatchSend before SQL, via two manual-reset events with a 10 s watchdog. Main thread attempts overlapping flush, changes a captured row again, adds another row and deletes an existing row; releases barrier and joins worker. Success and pre-SQL rejection variants. For rejection verify non-application, authorize single replay, verify captured old value independently of newer dirty state. Both variants then flush newer changes and check exact SQL IDs, payloads, counts. No arbitrary sleeps. Separate repeated rejection case checks unchanged retained payload, new attempt token, stale token rejection, one authorization per attempt and no automatic send.

Expected new probe 58/58 (successful concurrent 17, rejected concurrent 24, repeated rejection 17); prior controls 11+21+33, total 123 assertions, four probes. Main thread and one flush worker, deterministic schedule; not a stress test of admission races, many producers, callback reentrancy, capture failures or reconfiguration. No performance claim, crash durability or upstream submission. Runtime pending.

## Verified runtime result — 2026-12-12

Archive SHA256 independently matched: `17ad31506e02ed69bc64148eb46892331fa5f38e94d71d17a901264a36f01542`. Labs `48ce698cc87c00eb9a089b0d1663c5b5d364558c`; AB `37b28c0a2f88a062ae572f0d40a5e4ce1740cf91`; ABC1 `09a975734603a54ec7379bd2933c5eb38db562f0`; FPC 3.2.5; SQLite 3.54.1 alt1, all eleven fixture source-ID lines match, binary SHA256 `99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a`. Gate exit 0. One build: compiler 436363 lines, 9.5 s, 74 warnings, 110 notes; wall 10 s. Runtime phase 0 s at integer resolution.

| Probe | Assertions | Native elapsed |
|---|---:|---:|
| Ordinary | 11/11 | 3.95 ms |
| Block unresolved | 21/21 | 3.45 ms |
| Explicit resolution | 33/33 | 4.05 ms |
| Concurrent and repeated rejection | 58/58 | 205.95 ms |

123/123 assertions, 4/4 successful executions and zero unfreed blocks in all four HeapTrc reports. Concurrent successful send 17/17 (102.52 ms), rejected send 24/24 (102.32 ms), repeated rejection 17/17 (1 ms). Both concurrent probes reached the exact final SQL state with two rows; no barrier timeout, overlapping flush rejected, newer mutations preserved. These times include thread lifecycle and are not throughput benchmarks. No multi-producer stress or capture exception qualification yet; no framework change or upstream submission.
