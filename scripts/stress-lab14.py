#!/usr/bin/env python3
"""Bounded HTTP load generator for the Lab 13 server, from the client side.

Python stdlib only. Target host is ALWAYS 127.0.0.1; this script must
never benchmark public services or be used as evidence of server capacity.
Each worker uses its own HTTP/1.1 persistent connection when the server
supports it. Reports include Python, TCP and JSON validation overhead.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import http.client
import json
import math
import statistics
import sys
import time
from pathlib import Path

MAX_REQUESTS = 20000
MAX_WORKERS = 32
MAX_BODY_BYTES = 4096
ASSET_PATHS = (
    "/api/v1/assets/edge-01/health",
    "/api/v1/assets/edge-02/health",
)
SERVICE_PATH = "/api/v1/health"
SCENARIOS = {
    "service": (SERVICE_PATH,),
    "assets": ASSET_PATHS,
    "mixed": (SERVICE_PATH, *ASSET_PATHS),
}
LIVENESS = {"unknown", "alive", "late", "offline"}
FUNCTIONAL = {"unknown", "healthy", "degraded", "failed"}
ADMIN = {"enabled", "maintenance", "paused"}


def percentile(values: list[float], fraction: float) -> float:
    """Linear interpolation between adjacent sorted measurements."""
    if not values:
        return math.nan
    ordered = sorted(values)
    index = (len(ordered) - 1) * fraction
    left = math.floor(index)
    right = math.ceil(index)
    return ordered[left] + (ordered[right] - ordered[left]) * (index - left)


def check_response(path: str, status: int, body: bytes) -> None:
    if status != 200:
        raise ValueError(f"HTTP_{status}")
    if len(body) > MAX_BODY_BYTES:
        raise ValueError("response_too_large")
    payload = json.loads(body)
    if not isinstance(payload, dict):
        raise ValueError("non_object_json")
    if path == SERVICE_PATH:
        expected = {"status": "ok", "service": "lab-service", "apiVersion": "1"}
        if payload != expected:
            raise ValueError("invalid_service_contract")
        return

    expected_keys = {"assetId", "liveness", "functionalHealth", "adminMode",
                     "lastObservedAtMs"}
    requested_id = path.split("/")[4]
    if (set(payload) != expected_keys or payload.get("assetId") != requested_id or
            not isinstance(payload.get("liveness"), str) or
            payload["liveness"] not in LIVENESS or
            not isinstance(payload.get("functionalHealth"), str) or
            payload["functionalHealth"] not in FUNCTIONAL or
            not isinstance(payload.get("adminMode"), str) or
            payload["adminMode"] not in ADMIN or
            type(payload.get("lastObservedAtMs")) is not int or
            payload["lastObservedAtMs"] < 1):
        raise ValueError("invalid_asset_contract")


def request_once(conn: http.client.HTTPConnection, path: str) -> float:
    started = time.perf_counter()
    conn.request("GET", path, headers={"Accept": "application/json"})
    response = conn.getresponse()
    body = response.read(MAX_BODY_BYTES + 1)
    elapsed_ms = (time.perf_counter() - started) * 1000.0
    check_response(path, response.status, body)
    return elapsed_ms


def connect(port: int, timeout: float) -> http.client.HTTPConnection:
    return http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)


def warm_up(port: int, timeout: float, count: int, paths: tuple[str, ...]) -> None:
    conn = connect(port, timeout)
    try:
        for i in range(count):
            request_once(conn, paths[i % len(paths)])
    finally:
        conn.close()


def worker(port: int, timeout: float, count: int, worker_index: int,
           paths: tuple[str, ...]) -> tuple[list[float], list[str]]:
    latencies: list[float] = []
    errors: list[str] = []
    conn = connect(port, timeout)
    try:
        for i in range(count):
            path = paths[(worker_index + i) % len(paths)]
            try:
                latencies.append(request_once(conn, path))
            except (OSError, TimeoutError, ValueError, json.JSONDecodeError,
                    http.client.HTTPException) as exc:
                if len(errors) < 5:
                    errors.append(type(exc).__name__ + ": " + str(exc)[:120])
                # A broken HTTP/1.1 connection must not poison later requests.
                conn.close()
                conn = connect(port, timeout)
                # Record all errors even if the sample is capped.
                latencies.append(-1.0)
    finally:
        conn.close()
    return latencies, errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Bounded lab-only client load test (127.0.0.1 exclusively)"
    )
    parser.add_argument("--port", type=int, default=18099)
    parser.add_argument("--requests", type=int, default=300)
    parser.add_argument("--concurrency", type=int, default=4)
    parser.add_argument("--warmup", type=int, default=12)
    parser.add_argument("--timeout", type=float, default=2.0)
    parser.add_argument("--scenario", choices=sorted(SCENARIOS), default="mixed")
    parser.add_argument("--report", type=Path, help="Optional JSON evidence file")
    args = parser.parse_args(argv)

    if not (1024 <= args.port <= 65535):
        parser.error("port must be in 1024..65535")
    if not (1 <= args.requests <= MAX_REQUESTS):
        parser.error(f"requests must be in 1..{MAX_REQUESTS}")
    if not (1 <= args.concurrency <= min(MAX_WORKERS, args.requests)):
        parser.error("concurrency must be in 1..min(32, requests)")
    if not (0 <= args.warmup <= 500):
        parser.error("warmup must be in 0..500")
    if not (0.2 <= args.timeout <= 15.0):
        parser.error("timeout must be in 0.2..15.0")

    paths = SCENARIOS[args.scenario]
    try:
        warm_up(args.port, args.timeout, args.warmup, paths)
    except (OSError, TimeoutError, ValueError, json.JSONDecodeError,
            http.client.HTTPException) as exc:
        print("WARMUP_FAILED:", type(exc).__name__, str(exc), file=sys.stderr)
        return 2

    base, remainder = divmod(args.requests, args.concurrency)
    partitions = [base + int(i < remainder) for i in range(args.concurrency)]
    started = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(
        max_workers=args.concurrency, thread_name_prefix="lab14-client"
    ) as executor:
        jobs = [
            executor.submit(worker, args.port, args.timeout, count, i, paths)
            for i, count in enumerate(partitions)
        ]
        results = [job.result() for job in jobs]
    elapsed = max(time.perf_counter() - started, 1e-9)

    measurements = [v for group, _ in results for v in group]
    good = [v for v in measurements if v >= 0]
    failed = len(measurements) - len(good)
    sample_errors = [message for _, samples in results for message in samples][:8]
    report = {
        "test": "lab14-client-http-loopback",
        "timestamp_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "host": "127.0.0.1",
        "port": args.port,
        "scenario": args.scenario,
        "requests": args.requests,
        "concurrency": args.concurrency,
        "warmup_excluded": args.warmup,
        "elapsed_seconds": round(elapsed, 6),
        "success": len(good),
        "errors": failed,
        "requests_per_second_total": round(args.requests / elapsed, 2),
        "successful_requests_per_second": round(len(good) / elapsed, 2),
        "avg_ms": round(statistics.mean(good), 3) if good else None,
        "p50_ms": round(percentile(good, 0.50), 3) if good else None,
        "p95_ms": round(percentile(good, 0.95), 3) if good else None,
        "p99_ms": round(percentile(good, 0.99), 3) if good else None,
        "max_ms": round(max(good), 3) if good else None,
        "sample_errors": sample_errors,
        "note": ("Client-observed HTTP/1.1 persistent connection benchmark; "
                 "includes Python overhead, server is a 2-worker debug Lab 13 "
                 "with static fake data. NOT a server capacity benchmark."),
    }
    print(json.dumps(report, ensure_ascii=False, indent=2))
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print("EVIDENCE_FILE:", args.report)
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
