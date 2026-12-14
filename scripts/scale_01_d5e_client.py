#!/usr/bin/env python3
"""SCALE-01D5E remote offered-rate client; stdlib only, no server/database access."""
import argparse
import asyncio
import datetime
import hashlib
import http.client
import json
import os
import platform
import resource
import tarfile
import time
from pathlib import Path

from scale_01_rate import run_rate


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def http_get(host, port, path, timeout=3):
    conn = http.client.HTTPConnection(host, port, timeout=timeout)
    try:
        try:
            conn.request("GET", path, headers={"Connection": "close", "Host": f"{host}:{port}"})
            response = conn.getresponse()
            body = response.read(65536)
            return response.status, body
        except (OSError, http.client.HTTPException) as exc:
            raise RuntimeError(
                f"HTTP GET {path} to {host}:{port} failed: {type(exc).__name__}: {exc}"
            ) from exc
    finally:
        conn.close()


def server_metrics(host, port):
    status, body = http_get(host, port, "/metrics")
    require(status == 200, f"Remote /metrics returned HTTP {status}")
    values = {}
    for line in body.decode("ascii").splitlines():
        fields = line.split()
        require(len(fields) == 2 and fields[1].isdigit(), "Malformed remote metrics")
        require(fields[0] not in values, "Duplicate remote metric")
        values[fields[0]] = int(fields[1])
    require(values.get("ready") == 1, "Remote server is not ready")
    require(values.get("click_failed", 0) == 0, "Remote analytics worker failed")
    require(values.get("deferred_errors", 0) == 0, "Remote deferred dispatcher failed")
    return values


def wait_server_drain(host, port, timeout=30):
    started = time.monotonic()
    previous = None
    while time.monotonic() - started < timeout:
        current = server_metrics(host, port)
        if current.get("click_pending", 0) == 0 and current.get("deferred_pending", 0) == 0:
            if current == previous:
                return current, time.monotonic() - started
        previous = current
        time.sleep(0.1)
    raise RuntimeError("Remote server did not reach stable zero-pending drain")


def stable(values):
    if len(values) < 6:
        return False
    n = len(values) // 3
    return sum(values[-n:]) / n - sum(values[:n]) / n <= max(4, 0.10 * max(values))


def run_phase(host, port, count, rate, seconds, seed, directory, connections):
    directory.mkdir(parents=True, exist_ok=False)
    before = server_metrics(host, port)

    def sample():
        return {"metrics": server_metrics(host, port)}

    with (directory / "observed.tsv").open("w", buffering=262144) as output:
        row = asyncio.run(run_rate(port, count, rate, seconds, seed, output,
                                   sample, connections=connections, host=host))
    after, drain_seconds = wait_server_drain(host, port)

    counters = row["counts"]
    uncertain = (after.get("click_wait_failed", 0) - before.get("click_wait_failed", 0) +
                 after.get("click_wait_timeout", 0) - before.get("click_wait_timeout", 0))
    accepted = after.get("click_accepted", 0) - before.get("click_accepted", 0)
    committed = after.get("click_committed", 0) - before.get("click_committed", 0)
    confirmed = after.get("click_wait_confirmed", 0) - before.get("click_wait_confirmed", 0)
    require(counters.get("ok", 0) <= confirmed <= accepted,
            "Remote durable confirmation/HTTP accounting mismatch")
    require(accepted == committed, "Remote accepted/committed accounting mismatch")
    require(confirmed + uncertain == accepted, "Remote durable wait accounting mismatch")
    require(after.get("click_pending", 0) == after.get("deferred_pending", 0) == 0,
            "Remote server drain is not empty")
    refused_allowed = (
        after.get("deferred_rejected", 0) - before.get("deferred_rejected", 0) +
        after.get("click_rejected", 0) - before.get("click_rejected", 0) + uncertain
    )
    require(counters.get("refused", 0) <= refused_allowed,
            "Remote HTTP 503/refusal accounting mismatch")

    samples = [s for s in row["samples"]
               if "metrics" in s and 0 <= s["elapsed"] < seconds]
    sample_errors = sum("sample_error" in s for s in row["samples"])
    backlog = (
        stable([s["queue"] for s in samples]) and
        stable([s["metrics"].get("click_pending", 0) for s in samples]) and
        stable([s["metrics"].get("deferred_pending", 0) for s in samples])
    )
    row.update(
        server_metrics_before=before,
        server_metrics_after=after,
        server_drain_seconds=drain_seconds,
        server_uncertain_waits=uncertain,
        confirmed_not_observed_302=confirmed - counters.get("ok", 0),
        backlog_stable_screen=backlog,
        metrics_sample_errors=sample_errors,
    )
    row["rate_gate_pass"] = (
        counters.get("ok", 0) == row["offered"] and
        uncertain == 0 and sample_errors == 0 and backlog and
        row["p95_ms"] is not None and row["p95_ms"] <= 10.5 and
        row["p99_ms"] is not None and row["p99_ms"] <= 25
    )
    (directory / "result.json").write_text(json.dumps(row, indent=2) + "\n")
    print(
        f"D5E {directory.name}: offered={rate}/s, useful={row['correct_rps']:.1f}/s, "
        f"p95={row['p95_ms']} ms, p99={row['p99_ms']} ms, "
        f"queue_peak={row['queue_peak']}, scheduler_p99={row['scheduler_p99_ms']} ms, "
        f"gate={'PASS' if row['rate_gate_pass'] else 'FAIL'}, counts={counters}",
        flush=True,
    )
    return {k: v for k, v in row.items()
            if k not in ("samples", "latency_histogram_0p1ms", "good_latency_histogram_0p1ms")}


def archive(output):
    target = Path(str(output) + ".tar.xz")
    with tarfile.open(target, "w:xz", preset=6) as tar:
        tar.add(output, arcname=output.name)
    with target.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    checksum = Path(str(target) + ".sha256")
    checksum.write_text(f"{digest}  {target.name}\n")
    return target, checksum, digest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", required=True, help="Server LAN IPv4 address")
    parser.add_argument("--port", type=int, default=18080)
    parser.add_argument("--count", type=int, default=1_000_000)
    parser.add_argument("--connections", type=int, default=64)
    parser.add_argument("--output", help="Output directory (created, must not exist)")
    parser.add_argument("--full", action="store_true",
                        help="Use 15s warmups, 3x60s repeats and 600s soak")
    args = parser.parse_args()
    require(1024 <= args.port <= 65535, "Invalid TCP port")
    require(args.count == 1_000_000, "D5E is fixed to the qualified 1M catalog")
    require(args.connections == 64, "D5E uses exactly 64 persistent connections")

    timestamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    output = (Path(args.output).expanduser().resolve() if args.output else
              Path.cwd() / f"SCALE-01D5E-client-{timestamp}")
    output.mkdir(parents=True, exist_ok=False)

    warm_seconds, repeat_seconds, soak_seconds = ((15, 60, 600) if args.full else (5, 20, 60))
    report = {
        "campaign": "SCALE-01D5E",
        "status": "RUNNING",
        "host": args.host,
        "port": args.port,
        "catalog_count": args.count,
        "connections": args.connections,
        "client_queue_capacity": 256,
        "pre_send_age_budget_ms": 25,
        "full_duration": args.full,
        "warm_seconds": warm_seconds,
        "repeat_seconds": repeat_seconds,
        "soak_seconds": soak_seconds,
        "ramp_rates": [2000, 4000, 6000, 8000],
        "fallback": "one half-rate candidate, minimum 250 req/s",
        "client": {
            "hostname": platform.node(),
            "platform": platform.platform(),
            "python": platform.python_version(),
            "logical_cpus": os.cpu_count(),
            "load_average_start": os.getloadavg() if hasattr(os, "getloadavg") else None,
        },
        "phases": [],
    }
    phases = report["phases"]
    selected_rate = None
    exit_code = 0
    current_stage = "remote health preflight"

    def phase(name, rate, seconds, seed):
        nonlocal current_stage
        current_stage = f"phase {name}: remote metrics and offered-rate workload"
        row = run_phase(args.host, args.port, args.count, rate, seconds, seed,
                        output / name, args.connections)
        row["name"] = name
        phases.append(row)
        (output / "phases.json").write_text(json.dumps(phases, indent=2) + "\n")
        return row

    try:
        print(f"D5E remote preflight: {args.host}:{args.port}", flush=True)
        current_stage = "remote health preflight"
        status, body = http_get(args.host, args.port, "/health")
        require(status == 200 and body == b"alive", "Remote health check failed")
        print("D5E remote preflight: /health PASS", flush=True)
        current_stage = "remote readiness preflight"
        status, body = http_get(args.host, args.port, "/ready")
        require(status == 200 and body == b"ready", "Remote readiness check failed")
        print("D5E remote preflight: /ready PASS", flush=True)
        current_stage = "initial remote metrics"
        report["server_metrics_initial"] = server_metrics(args.host, args.port)

        candidate = None
        for index, rate in enumerate((2000, 4000, 6000, 8000)):
            phase(f"ramp-{rate}-warm", rate, 5, 1701 + index)
            measured = phase(f"ramp-{rate}", rate, 10, 2701 + index)
            if not measured["rate_gate_pass"]:
                break
            candidate = rate
        if candidate is None:
            phase("ramp-1000-warm", 1000, 5, 1801)
            if phase("ramp-1000", 1000, 10, 2801)["rate_gate_pass"]:
                candidate = 1000
        report["initial_candidate_rate"] = candidate

        candidates = []
        if candidate is not None:
            candidates.append(candidate)
            fallback = max(250, candidate // 2)
            if fallback < candidate:
                candidates.append(fallback)

        attempts = []
        for candidate_index, rate in enumerate(candidates):
            repeat_gates = []
            for repeat in range(1, 4):
                seed = 3700 + candidate_index * 100 + repeat
                phase(f"repeat-{rate}-{repeat}-warm", rate, warm_seconds, seed)
                measured = phase(f"repeat-{rate}-{repeat}", rate,
                                 repeat_seconds, seed + 1000)
                repeat_gates.append(measured["rate_gate_pass"])
                if not measured["rate_gate_pass"]:
                    break
            repeats_pass = len(repeat_gates) == 3 and all(repeat_gates)
            soak_pass = False
            if repeats_pass:
                phase(f"soak-{rate}-warm", rate, warm_seconds, 5700 + candidate_index)
                soak_pass = phase(f"soak-{rate}", rate, soak_seconds,
                                  6700 + candidate_index)["rate_gate_pass"]
            attempts.append({
                "rate": rate,
                "repeat_gates": repeat_gates,
                "repeats_pass": repeats_pass,
                "soak_pass": soak_pass,
            })
            if repeats_pass and soak_pass:
                selected_rate = rate
                break

        report["rate_attempts"] = attempts
        report["selected_rate"] = selected_rate
        report["status"] = (
            "REMOTE FULL RATE GATE PASS" if selected_rate is not None and args.full else
            "REMOTE SHORT RATE GATE PASS / FULL DURATION NOT RUN"
            if selected_rate is not None else
            "NO REMOTE RATE QUALIFIED"
        )
        if selected_rate is None:
            exit_code = 3
    except Exception as exc:
        report["status"] = "HARNESS ERROR"
        report["failure_stage"] = current_stage
        report["error_type"] = type(exc).__name__
        report["error"] = repr(exc)
        exit_code = 2
    finally:
        report["client_cpu_seconds"] = resource.getrusage(resource.RUSAGE_SELF).ru_utime + resource.getrusage(resource.RUSAGE_SELF).ru_stime
        report["client_max_rss_kib"] = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        report["load_average_end"] = os.getloadavg() if hasattr(os, "getloadavg") else None
        report["finished_utc"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (output / "result.json").write_text(json.dumps(report, indent=2) + "\n")
        target, checksum, digest = archive(output)
        print(f"RESULT: {report['status']}", flush=True)
        print(f"OUTPUT: {output}", flush=True)
        print(f"ARCHIVE: {target}", flush=True)
        print(f"SHA256: {digest}", flush=True)
        print(f"CHECKSUM: {checksum}", flush=True)
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
