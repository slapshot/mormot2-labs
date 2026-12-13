# HTTP-BASE-01 method

[Italiano](HTTP-BASE-01.it.md) · [Qualification](../evidence/2026-12-13-http-base-01.md)

Lab 13 owns the controller and the loopback server composition root. The controller handles routing and response policy, the presenter serializes the public DTOs and the fake reader supplies deterministic data through its interface. The server stops its workers before the controller is released. Lab 14 independently consumes the same contract with its Pascal and TypeScript clients. Labs 15 and 16 share one external runner and the same Lab 13 executable within each allocator profile.

## Source audit

The local official checkout was clean at `18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff`. The async constructor consumes all four experimental options as follows.

| CLI | Upstream flag | Behavior in this revision |
|---|---|---|
| `intern` | `hsoHeadersInterning` | Allocates an interning slot and assigns it to the HTTP request context. |
| `smooth` | `hsoThreadSmooting` | Reuses active polling workers first and wakes more as needed. Its constructor branch excludes CPU and socket affinity. |
| `affinity` | `hsoThreadCpuAffinity` | Attempts to bind the async listener and pool workers to individual logical CPUs. The runner samples effective thread masks. |
| `nostats` | `hsoNoStats` | Suppresses the increments in `THttpServerSocketGeneric.IncStat`. Client-side accounting remains authoritative. |

[Option definitions](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.server.pas#L495-L546) · [Async constructor](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L8463-L8508) · [Polling wakeup](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.async.pas#L5683-L5791) · [Affinity assignment](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.threads.pas#L4472-L4487) · [Counter guard](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/net/mormot.net.server.pas#L3444-L3450)

`mormot.uses.inc` places `mormot.core.fpcx64mm` first when FPC defines `FPC_X64MM` and undefines `FPC_LIBCMM`. The unit defaults to `FPCMM_SERVER` and installs its allocator in initialization. Both release builds use `-O2`. The native variant adds `-dFPC_X64MM`. The runner checks the actual link map for the allocator entry point and initializer, logs the compiler command and hashes the executable it owns for load. RTL debug retains `-O1 -g -gl -gh`. The HTTP fixture uses an in-memory synthetic reader, so the SQLite source ID is N/A for the HTTP measurements.

[Uses include](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/mormot.uses.inc#L9-L28) · [Allocator defaults](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.fpcx64mm.pas#L55-L78) · [Allocator initialization](https://github.com/synopse/mORMot2/blob/18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff/src/core/mormot.core.fpcx64mm.pas#L4236-L4260)

## Measurement contract

- The runner starts a fresh server on an ephemeral `127.0.0.1` port and waits for its own READY record. It uses stdin shutdown with a bounded kill-and-reap fallback and holds an exclusive lock shared with the parallel build runner. Run other local builds and tests outside the measurement window.
- Each Python process drives one persistent HTTP/1.1 connection and issues a new request only after the previous reply. Load uses `GET /api/v1/assets/edge-01/health`. Separate preflight and postflight probes also validate `/api/v1/health`. Every load response must match the independently verified asset body byte for byte and return status 200.
- Screening uses 5 s warm-up and 10 s measurement. In each lab and allocator, the recorded baseline and the fastest eligible non-baseline screening case are each repeated three times with 5 s warm-up and 20 s measurement. The baseline uses two sync workers in Lab 15 and four async workers in Lab 16, subject to available CPUs. Pair ordering alternates. The smoke profile uses 1 s per phase. Warm-up and measurement use separate connections.
- Each measured request attempt is accounted for as success, wrong status, wrong body, connect, write, read or timeout error. Percentiles use nearest rank over successful responses. Throughput divides correct responses by measured client elapsed time. The runner records CPU time as a fraction of wall time, where 100% is one logical CPU. RSS and thread peaks are sampled from Linux procfs. HWM is the kernel-reported process high-water mark and includes warm-up.
- The historic comparisons of transport, worker count, RTL versus the native allocator and single async options were recovered within the standalone scope. Historical tooling used `wrk`, a broader connection sweep and allocator subprofiles. Those experiments remain historical. This recovery uses a closed-loop Python driver on the same host as the server. Client CPU consumption, scheduling, kernel and shared caches limit attribution to a single option or allocator.

[Normative specification](../../labs/15-http-benchmark/SPEC.md) · [Lab 16 comparison](../../labs/16-http-options/SPEC.md)
