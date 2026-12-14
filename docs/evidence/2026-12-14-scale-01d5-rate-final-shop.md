# SCALE-01D5 — Standalone local offered-rate result (Omarchy shop)

Execution: 2026-12-14 08:39:20Z. Source branch `feature/lab-scale-01-02`, labs commit `7a149fcce790d401e176b4ea5e74d0c23f1df5f5`; mORMot2 `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`; FPC 3.2.5; Python 3.14.10; kernel `7.3.6-17-omarchy`; SQLite dynamic 3.54.1 alt1, Source ID `555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1`. Profile `rate-final`, RTL, TRWLightLock, RESIDENT 1M Zipf1, DURABLE deferred/POLL, pool4, 64 client connections, 256 client queue, 25ms pre-send age budget, 5s warmup / 20s repeat / 60s soak protocol. One RTL release build, 4.9s, 56 warnings/81 notes; no Pascal change, no historical native/HeapTrc/SERVER/crash gates rerun.

Archive: `SCALE-01D5-rate-final-20261214T083920Z-6yq8f4vd.tar.xz` (3,041,992 bytes). SHA256 independently recomputed and matches sidecar: `dd20f9f96e8c0816cd56536c8a03b49ca6566277d9ed8ca79774a75fc876f496`.

## Result: NO LOCAL RATE QUALIFIED

The runner chose 2,000 req/s from the ramp (measured ramp phase passed) and stopped the repeat sequence at its first failed trial. It then tried exactly one half-rate fallback, 1,000 req/s, which also failed its first repeat. No further repeats and no soak were run. `d5_selected_rate=null`; status `NO LOCAL RATE QUALIFIED / capacity NOT QUALIFIED`.

| Phase | Offered | Correct 302 | Correct/s | p95 ms | p99 ms | Client drops before send | Gate |
|---|---:|---:|---:|---:|---:|---:|---|
| 2k ramp warm | 10,000 | 9,816 | 1,963.2 | 8.0 | 18.5 | 184 expired | warm fail |
| 2k ramp | 20,000 | 20,000 | 2,000.0 | 8.1 | 23.0 | 0 | PASS |
| 4k ramp warm | 20,000 | 13,446 | 2,689.2 | 49.7 | 58.4 | 6,423 expired + 131 queue | FAIL |
| 4k ramp | 40,000 | 32,085 | 3,208.5 | 45.5 | 53.9 | 7,915 expired | FAIL |
| 2k repeat warm | 10,000 | 9,532 | 1,906.4 | 23.2 | 40.4 | 212 queue + 256 expired | warm fail |
| 2k repeat 1 | 40,000 | 39,936 | 1,996.8 | 8.0 | 8.7 | 64 expired | FAIL |
| 1k fallback warm | 5,000 | 5,000 | 1,000.0 | 36.8 | 47.2 | 0 | FAIL |
| 1k fallback repeat 1 | 20,000 | 19,532 | 976.6 | 38.0 | 60.6 | 189 queue + 279 expired | FAIL |

The gate requires every scheduled request to be observed as a correct 302, zero client pre-send drops, no uncertainty/sample errors, p95<=10.5ms and p99<=25ms, sampled backlog stability and successful drain. At the 2k repeat the HTTP latency percentiles were within threshold, but 64/40,000 requests expired in the bounded client queue, so the strict end-to-end gate failed. At 1k the fallback also showed elevated intended-start latency and 468 client drops. These are client-side queue/age drops, not HTTP 503 or server transport errors. The same-host generator and server share CPU/scheduler/storage; this run cannot separate client, host, and server causes. At 4k samples showed all 64 client workers occupied, client queue peak 256, click pending high-water 128 and deferred pending 64. At 1k measured phase the client queue also reached 256. No causal storage diagnosis is established.

## Independent persistence verification

The archive contains both SQLite DBs and WAL/SHM sidecars. Independent Python SQLite read-only checks returned `PRAGMA integrity_check = ok` for both. Catalog has exactly 1,000,000 canonical active, unexpired rows. Click DB has 149,347 rows, sequence 1..149,347 contiguous, empty click_journal. All eight phase TSVs contain 149,347 unique observed IDs in aggregate; each ID maps to the exact DB payload (normalizing TSV numeric rank to `l<rank>`). No duplicate, missing, extra, or mismatched IDs. Server final counters agree: deferred_accepted/attempt_302/click_accepted/click_committed/click_durable_seq/click_wait_confirmed all 149,347; 503/rejected/unconfirmed/failed/timeouts/pending/errors all zero. Thus no acknowledged event loss was observed in this run.

Final counters: click wait max 486.793ms; append max 141.580ms; apply max 453.388ms; click queue high-water 128; deferred high-water 64; batch max 64. These are cumulative engine counters, not isolated fsync measurements. Server VmHWM 258,668 KiB (~252.6 MiB), PSS 254,813 KiB (~248.8 MiB).

## Decision

D4B remains complete and RW remains the screening finalist only; critical remains default absent stronger evidence. D5 has **not** qualified sustainable capacity at either 2k or 1k under the strict repeat gate. A single 2k ramp passed and the 2k repeat's completed-response percentiles were good, but it did not meet zero-drop/repeat criteria. No soak was run. Do not publish 2k or 1k as a sustainable capacity figure.

Next work should not repeat D4B or historical native gates. Use a separate/isolated load generator or an isolated host, retain exact intended-start accounting and strict ACK semantics, and first diagnose bounded-client queue expiry and latency variance. Keep WAL/FULL, no relaxation of the gate, no production lock/default change. Full-duration 3x60s + 600s soak and remote/isolated qualification remain open; SCALE-02 is a separate subsequent phase.
