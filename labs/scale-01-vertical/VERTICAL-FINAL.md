# SCALE-01D4B/D5 — Mixed workload and local offered-rate gate

Status: EXECUTED / NO SUSTAINABLE RATE QUALIFIED. Historical protocol below. [D4A evidence](../../docs/evidence/2026-12-14-scale-01d4a.md). No Pascal changes. One release RTL build; no rerun of historical native, DEBUG, SERVER or crash campaigns. New driver checks only. Run:

`python3 scripts/qualify-scale-01.py --profile vertical-final --client-threads 2`

## D4B — mixed workload

Four fresh 1M RESIDENT fixtures, Zipf1, RTL, DURABLE deferred/POLL, pool4, 64 wrk connections, WAL/FULL, capacity4096. Critical/RW then RW/critical, 5s warmup/10s measured per cell (60s total nominal). One separately paced writer alternates l1 between v1/1 and v2/1, max50 cycles/s, checks POST204 and exact durable GET302 with event ID before next mutation. Reader domain allows either valid l1 target; no exact per-request correlation in wrk. Initial 64 exact read wave, every post-ACK writer ID checked in SQL, exact final l1 state and canonical other rows, counter/queue/drain and journal checks. Writer stops before drain, separate time denominator. Select lock among pairs with zero 503/transport/uncertain waits and positive writer progress; prefer both runs and warmups reaching >=40 writes/s, then lower worst measured reader p99, then higher minimum useful RPS, deterministic tie break. This is a screening heuristic, not production-default decision.

## D5 — local read-only finalist rate gate

One fresh 1M Zipf1 fixture with selected lock and same DURABLE deferred/POLL configuration. No concurrent mutations in D5; D4B covers mixed screening, not mixed sustainable capacity. Earlier OFF/ASYNC evidence retained, not requalified here. Stdlib Python asyncio generator (Python >=3.11), 64 connections, no HTTP pipelining, bounded 256-job client queue. Absolute monotonic intended-start timestamps, paced independently of completions, no unbounded catch-up; scheduled/queue/expired-before-send drops explicitly counted. 25ms admission age budget, 6s per-request timeout. Exact status/Location/ID for every observed 302, exact SQLite join over all observed IDs including warmups, primary key rejects duplicates. Each phase drains, samples server metrics/procfs, retains histograms rounded upward to 0.1ms, intended-start latency for completed responses, separate successful histogram; counts drops/errors rather than hiding them from denominator. Generator and server share host; scheduler lateness and client CPU reported, possible generator saturation. No TLS.

Ramp 2k/4k/6k/8k offered/s, 5s warmup+10s measure each, stop at first failing rate, fallback 1k if first fails. Highest passing measured rate is provisional candidate, not extrapolated maximum. Three repeated trials at candidate; fail fast on first failed measured trial. If candidate repeats or soak fail, retry exactly once at half the selected rate (minimum 250 req/s), with three repeats and soak; no unbounded rate search. Soak only if all three repeats pass. Warmups retained; semantic/protocol error fails immediately. Conservative rate gate: all scheduled requests observed as correct 302, zero uncertainty/sample errors, p95<=10.5ms and p99<=25ms, no growing sampled client/click/dispatcher queues (first/last third means differ by no more than max(4, 10% sampled peak) upward, at least six samples), stable zero server pending after drain. Backlog criterion is a finite sampled screen, not proof of stability. Final SQL integrity/identity/namespace/payload/queue checks required even if no rate qualifies. Exit3 when no candidate passes repeated gate and soak; evidence preserved.

Default HOME short duration: 5s warmup +20s measured x3, then 5s warmup +60s soak. At most 260s nominal combined D4B+D5 load, less on early stop; builds, fixtures, SQL/archiving additional. `--d5-full` uses 15s+60s x3 and 15s+600s soak per original finalist protocol. To avoid repeating D4B later, use `--profile rate-final --d5-policy rw --d5-full` (replace rw with observed finalist). Even full-duration local pass is not isolated/independent-host qualification. No production guarantee, mixed-rate sustainable claim, deferred lifecycle fault closure or horizontal scale claim. Preserve raw local artifacts and checksum. Evidence: SCALE-01D4B-D5-vertical-final-* or SCALE-01D5-rate-final-* under build/evidence.


Executed HOME: [verified evidence](../../docs/evidence/2026-12-14-scale-01d4b-d5.md). D4B complete, RW selected. D5 no local rate qualified; repeats/soak incomplete. Do not rerun D4B for D5 follow-up.


Executed standalone on Omarchy shop: [D5 evidence](../../docs/evidence/2026-12-14-scale-01d5-rate-final-shop.md). 2k ramp PASS, repeated 2k FAIL on 64 client pre-send expiries; half-rate 1k fallback FAIL on latency and client drops. No soak; no local sustainable rate qualified. All 149347 observed IDs independently reconciled; both DBs integrity OK. D4B not repeated.


## SCALE-01D5E — separate LAN generator

The D5 local run did not qualify capacity because the same-host generator had bounded-client drops. D5E moves only the generator to a separate private-LAN host while retaining the qualified SQLite server baseline. [D5E contract](D5E-REMOTE.md). Executed: [D5E evidence](../../docs/evidence/2026-12-14-scale-01d5e-remote.md). NO REMOTE RATE QUALIFIED; server DB/log missing from final archive. Do not rerun unchanged.
