# SCALE-01D5E — Separate LAN load generator and server-side I/O telemetry

Status: EXECUTED / NO REMOTE RATE QUALIFIED. Historical protocol follows. This is the next isolated-generator qualification after local D5. It does not repeat D4B or native/HeapTrc/SERVER/crash campaigns.

## Topology and scope

- Server: the Omarchy workstation running the already qualified FPC 3.2.5, mORMot2 pin, and dynamic SQLite 3.54.1 alt1. It owns the 1M RESIDENT catalog and DURABLE click database.
- Client: a separate Linux host/VM on the same private LAN. It runs only the stdlib asyncio offered-rate generator; it does not open or inspect the server databases.
- The server binds to one explicit LAN IPv4 supplied as the final optional `serve` argument. All historical invocations still bind to `127.0.0.1`. No wildcard bind is used by the launcher.
- HTTP is unauthenticated and unencrypted. Use only a trusted private test LAN, a synthetic fixture, a dedicated port, and a firewall rule allowing only the single client address. Never port-forward or expose this listener to WAN/Internet/production.
- This measures end-to-end capacity with a separate generator and includes LAN latency. It is not a pure loopback server ceiling, disk-only fsync measurement, or WAN qualification.

## Workload and gate

One RTL release build, 1M Zipf1 RESIDENT links, TRWLightLock candidate, 4 async workers, one listener, DURABLE deferred responses, SQLite WAL/FULL, POLL watermark wait, bounded analytics capacity 4096. 64 persistent client connections, bounded client queue 256, absolute intended-start pacing, no HTTP pipelining, 25ms pre-send age budget, 6s request timeout. Exact 302 Location and event ID validation; remote `/metrics` sampled every 500ms. Every observed ID is written to TSV for offline exact SQL reconciliation.

Ramp 2k/4k/6k/8k req/s, 5s warmup + 10s measured per rate, stop at first failed measured rate. If 2k fails, one 1k fallback ramp. Highest passing ramp becomes candidate. Three measured repeats with warmup before each; fail fast on first repeat failure. If repeats fail or soak fails, try exactly one half-rate candidate (minimum 250 req/s). Soak only after three passing repeats.

Default short profile: 5s warmups, 20s repeats, 60s soak. `--full`: 15s warmups, 60s repeats, 600s soak. Use `--full` for the final qualification attempt.

## Server-side telemetry

`scale_01_d5e_monitor.py` samples the server process every 500ms: CPU ticks, VmRSS/VmHWM/VmSize, thread count, process read/write bytes and Linux block-device `/proc/diskstats`. The client samples application backlog/counters from remote `/metrics`. These data help distinguish client scheduling/queue saturation from server process and storage pressure. Diskstats are system-wide device counters and are not an isolated per-SQLite fsync timer.

## Execution

On the server workstation, after a clean pull of `feature/lab-scale-01-02`:

```bash
export SCALE_D5E_CLIENT_IP=<private-LAN-IPv4-of-the-client>
bash scripts/run_scale_01_d5e_server.sh
```

The launcher verifies the toolchain and exact SQLite 3.54.1 alt1 source ID, builds one RTL release binary, creates owned DB fixtures under `build/evidence`, binds only the server's route-selected LAN address on TCP 18080, and waits for graceful shutdown. Run it in tmux. If UFW is active, allow only the supplied client address to TCP 18080. Do not disable the firewall.

Copy only the two Python client files to the client host (no repository checkout or SQLite install required):

```bash
ssh <user>@<client-ip> 'mkdir -p ~/scale-01-d5e'
scp scripts/scale_01_rate.py scripts/scale_01_d5e_client.py \
  <user>@<client-ip>:~/scale-01-d5e/
```

On the client host (Python >=3.11), use the server IP printed by the launcher:

```bash
python3 -m py_compile ~/scale-01-d5e/scale_01_rate.py \
  ~/scale-01-d5e/scale_01_d5e_client.py
OUT="$HOME/scale-01-d5e/run-$(date -u +%Y%m%dT%H%M%SZ)"
python3 ~/scale-01-d5e/scale_01_d5e_client.py \
  --host <server-LAN-IPv4> --port 18080 --full --output "$OUT"
```

When the client has finished, press Enter in the server terminal for graceful shutdown. Copy the client `.tar.xz` and `.sha256` sidecar into the printed server run directory, then run:

```bash
python3 scripts/verify_scale_01_d5e.py \
  --server-dir <printed-server-run-directory> \
  --client-archive <server-run-directory>/<client-archive-name>.tar.xz
```

The verifier checks both SQLite integrity, canonical 1M catalog state, click sequence/journal, exact observed ID-to-payload reconciliation, server final counters and client archive checksum. It emits a combined private archive and SHA256. Raw host/process telemetry and archives remain local under ignored `build/evidence`; do not commit them.

## Interpretation

- A full gate pass qualifies only the tested rate on this two-host LAN setup and exact toolchain.
- A short gate pass is a screen; full-duration qualification remains open.
- A persistence pass with a capacity failure means data integrity/ACK accounting held, but no sustainable rate was qualified.
- A client pre-send/scheduler drop is not an HTTP 503 and must not be attributed to server admission.
- No production allocator/lock/default changes are authorized by this experiment. Critical remains the product default; RW is a screening candidate only.

## One-command remote orchestration

The server launcher can perform the entire sequence over the user's existing SSH configuration/agent. Set the client private IPv4 and SSH username, then run the launcher on the Omarchy server:

```bash
export SCALE_D5E_CLIENT_IP=<client-private-LAN-IPv4>
export SCALE_D5E_CLIENT_USER=<SSH-user>
export SCALE_D5E_AUTO_CLIENT=1
bash scripts/run_scale_01_d5e_server.sh
```

Automatic mode checks remote Python >=3.11, copies the two client scripts, starts the server, runs the full D5E campaign remotely, retrieves the client archive/checksum, gracefully stops the server, and invokes the independent verifier. The client exit code is recorded; a capacity FAIL still preserves and verifies evidence. The SSH identity is taken from the local SSH agent/configuration; no key or credential is stored in the repository. If automatic mode is unset or zero, the launcher waits for a manually run client and Enter for graceful shutdown.


## 2026-12-14 first remote attempt — connectivity preflight failure

The first full D5E invocation built and started the server successfully on `<server-private-LAN-IPv4>:18080`; its local health/readiness checks passed. The Debian client `<client-private-LAN-IPv4>` then timed out before any workload phase. Server counters remained at zero requests, zero accepted clicks, and zero journal rows. Both SQLite integrity checks passed and the one-million-row catalog was canonical. This is **not a capacity result** and does not qualify durable persistence under load. The evidence points to the client-to-server TCP/HTTP path (host firewall, network ACL, or route); it does not identify which control blocked the connection.

Before repeating the full campaign, verify that TCP `18080` from `<client-private-LAN-IPv4>` to `<server-private-LAN-IPv4>` is allowed on the private lab network. If UFW is active on the server, add only this source-scoped rule:

```bash
sudo ufw allow from <client-private-LAN-IPv4> to any port 18080 proto tcp
sudo ufw status verbose
```

The client now records the exact preflight stage and HTTP endpoint on failure. The verifier distinguishes database structural integrity from persistence-under-workload: an empty database with zero accepted events is no longer reported as a persistence PASS.

Executed separate-generator campaign: [review](../../docs/evidence/2026-12-14-scale-01d5e-remote.md). No rate qualified; server DB/log evidence missing, HTTP/remote accounting only.
