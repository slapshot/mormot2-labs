#!/usr/bin/env python3
"""SCALE-01A: local functional gate and optional bounded fixed-key screening.

No remote hosts, no installs, no Git mutation. The runner is deliberately not
an open-loop capacity test or an analytics/journal qualification.
"""
import argparse
import asyncio
import concurrent.futures
import contextlib
import csv
import datetime
import fcntl
import hashlib
import http.client
import json
import os
from pathlib import Path
import platform
import random
import re
import shutil
import signal
import socket
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
LAB = "scale-01-vertical"
EVIDENCE = ROOT / "build" / "evidence"
LUA = ROOT / "labs" / LAB / "validate.lua"
TARGET = "https://example.invalid/"
PREFIX = "SCALE_RESULT"
USED_PORTS = set()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(path):
    with open(path, "rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def capture(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True, timeout=30).strip()


def execute(args, log, *, env=None, cwd=ROOT, timeout=240):
    args = [str(x) for x in args]
    print("\033[34m" + " ".join(args) + "\033[0m", flush=True)
    with log.open("w") as out:
        out.write("COMMAND " + json.dumps(args) + "\n")
        out.flush()
        result = subprocess.run(args, cwd=cwd, env=env, stdout=out,
                                stderr=subprocess.STDOUT, timeout=timeout)
        out.write(f"\nEXIT {result.returncode}\n")
    require(result.returncode == 0, f"Command failed: {log}")
    return log.read_text(errors="replace")


def build(report, profile, env):
    debug = profile == "debug"
    directory = ROOT / "build" / ("labs" if debug else "benchmarks")
    if profile == "server":
        directory = directory / "mm" / "server"
    binary = directory / LAB / LAB
    map_file = binary.with_suffix(".map")
    binary.unlink(missing_ok=True)
    map_file.unlink(missing_ok=True)
    build_env = dict(env, LAB_BUILD_PROFILE="debug" if debug else "benchmark",
                     LAB_MEMORY_MANAGER="rtl" if debug else profile)
    execute(["bash", ROOT / "scripts/build-labs.sh", LAB],
            report / f"build-{profile}.log", env=build_env)
    require(binary.is_file() and os.access(binary, os.X_OK), "Missing executable")
    if not debug:
        require(map_file.is_file(), f"Missing link map: {profile}")
        shutil.copyfile(map_file, report / f"{profile}.map")
        symbols = []
        for line in map_file.read_text(errors="replace").splitlines():
            match = re.fullmatch(r"\s*(0x[0-9a-fA-F]+)\s+(\S+)$", line)
            if match and int(match[1], 16):
                symbols.append(match[2].upper())
        native = any(s.startswith("MORMOT.CORE.FPCX64MM_$$_INIT$") for s in symbols)
        libc = any(s.startswith("MORMOT.CORE.FPCLIBCMM_$$_INIT$") for s in symbols)
        require(native == (profile == "server") and not libc,
                f"{profile}: allocator initializer mismatch")
        require(not any("HEAPTRC_" in s for s in symbols), "HeapTrc linked in release")
        prefix = ("MORMOT.CORE.FPCX64MM_$$__" if native else "SYSTEM_$$_SYS")
        for operation in ("GETMEM$", "FREEMEM$"):
            require(any(s.startswith(prefix + operation) for s in symbols),
                    f"{profile}: allocator function missing from map: {operation}")
    return binary


def native_suite(binary, report, profile, env):
    directory = report / f"native-{profile}"
    directory.mkdir()
    heap = directory / "heaptrc.log"
    test_env = dict(env)
    if profile == "debug":
        test_env["HEAPTRC"] = f"log={heap}"
    else:
        test_env.pop("HEAPTRC", None)
    log = execute([binary], directory / "native.log", env=test_env,
                  cwd=directory, timeout=180)
    result = re.search(
        r"^NATIVE_RESULT assertions=([1-9]\d*) failed=0 cases_failed=0\s*$",
        log, re.MULTILINE)
    require(result and "All tests passed successfully." in log,
            f"Native suite failed: {profile}")
    if profile == "debug":
        require(heap.is_file() and re.search(r"\b0\s+unfreed memory blocks",
                                              heap.read_text()), "HeapTrc gate failed")
    return int(result[1])


def free_port():
    for _ in range(100):
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        if port not in USED_PORTS:
            USED_PORTS.add(port)
            return port
    raise RuntimeError("No unused loopback port")


def request(port, path, method="GET", body=None, conn=None):
    owned = conn is None
    if owned:
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    try:
        conn.request(method, path, body=body)
        response = conn.getresponse()
        return response.status, response.getheader("Location"), response.read()
    finally:
        if owned:
            conn.close()


def expect(port, path, status, *, location=None, body=None, method="GET", payload=None,
           conn=None):
    actual, target, content = request(port, path, method, payload, conn)
    require(actual == status, f"{method} {path}: expected {status}, got {actual}")
    if location is not None:
        require(target == location, f"{path}: unexpected Location {target!r}")
    if body is not None:
        require(content == body, f"{path}: unexpected response body")
    return content


def fixture_target(index):
    return f"{TARGET}v1/{index}"


def mutation(code, target, expiry=0, active=1):
    return f"{code}\t{target}\t{expiry}\t{active}".encode("ascii")


class Server:
    """Owns exactly one child process, all its listeners and the private log."""

    def __init__(self, binary, directory, *, profile, mode, count, listeners=1,
                 workers=2, transport="async", option="baseline", db=None,
                 reopen=False, policy="critical", click_db=None, click_capacity=64,
                 click_mode="async", wait_policy="poll",
                 response_policy="blocking", heaptrc_path=None):
        self.binary = binary
        self.directory = directory
        self.profile = profile
        self.port = free_port()
        self.mode = mode
        self.policy = policy
        self.analytics_mode = click_mode if click_db is not None else "off"
        self.wait_policy = wait_policy
        self.response_policy = response_policy
        self.env = None if heaptrc_path is None else dict(os.environ, HEAPTRC=f"log={heaptrc_path}")
        require(response_policy in ("blocking", "deferred") and
                (response_policy == "blocking" or (self.analytics_mode.startswith("durable") and
                 listeners == 1 and transport == "async")), "Invalid response policy")
        require(wait_policy in ("poll", "event") and
                (wait_policy == "poll" or self.analytics_mode.startswith("durable")),
                "Invalid wait policy")
        self.count = count
        self.db = str(db) if db is not None else "-"
        self.command = [str(binary), "serve", str(self.port), str(listeners),
                        str(workers), mode, str(count), self.db,
                        "reopen" if reopen else "new", option, transport, policy]
        if click_db is not None:
            self.command.extend([click_mode, str(click_db), str(click_capacity)])
            if wait_policy != "poll" or response_policy == "deferred":
                self.command.append(wait_policy)
            if response_policy == "deferred":
                self.command.append(response_policy)
        self.proc = None
        self.output = None
        self.killed = False
        self.log = directory / "server.log"

    def __enter__(self):
        self.directory.mkdir(parents=True, exist_ok=False)
        (self.directory / "command.json").write_text(json.dumps(self.command) + "\n")
        self.output = self.log.open("w")
        try:
            self.proc = subprocess.Popen(self.command, cwd=self.directory,
                                         stdin=subprocess.PIPE, stdout=self.output,
                                         stderr=subprocess.STDOUT, start_new_session=True, env=self.env)
            deadline = time.monotonic() + 90
            marker = f"READY scale-01 {self.port} "
            while time.monotonic() < deadline:
                require(self.proc.poll() is None, f"Server exited: {self.log}")
                log = self.log.read_text(errors="replace")
                if marker in log:
                    expected = "ALLOCATOR SERVER " if self.profile == "server" else "ALLOCATOR RTL"
                    require(expected in log, "Runtime allocator flag mismatch")
                    require(f"LOCK_POLICY {self.policy}\n" in log, "Lock policy mismatch")
                    require(f"ANALYTICS_MODE {self.analytics_mode}\n" in log,
                            "Analytics mode mismatch")
                    require(f"WAIT_POLICY {self.wait_policy}\n" in log,
                            "Wait policy mismatch")
                    require(f"RESPONSE_POLICY {self.response_policy}\n" in log,
                            "Response policy mismatch")
                    expect(self.port, "/health", 200, body=b"alive")
                    expect(self.port, "/ready", 200, body=b"ready")
                    return self
                time.sleep(0.05)
            raise RuntimeError(f"Readiness timeout: {self.log}")
        except BaseException:
            self.stop(force=True)
            raise

    def crash(self):
        require(self.proc is not None and self.proc.poll() is None, "No server to crash")
        self.killed = True
        self.proc.kill()
        self.proc.wait(timeout=10)
        require(self.proc.returncode == -signal.SIGKILL, "Unexpected crash status")

    def stop(self, force=False):
        if self.proc is None:
            if self.output is not None:
                self.output.close()
            return
        try:
            if self.proc.poll() is None:
                if force:
                    self.proc.kill()
                else:
                    try:
                        self.proc.stdin.write(b"\n")
                        self.proc.stdin.flush()
                    except BrokenPipeError:
                        pass
                try:
                    self.proc.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    self.proc.kill()
                    self.proc.wait(timeout=10)
                    if not force:
                        raise RuntimeError(f"Server failed to drain: {self.log}")
            if not force and not self.killed:
                require(self.proc.returncode == 0, f"Server shutdown failed: {self.log}")
        finally:
            self.proc.stdin.close()
            self.output.close()

    def __exit__(self, kind, value, trace):
        self.stop(force=kind is not None)
        return False


def wire_basics(server, count):
    port = server.port
    expect(port, "/plain", 200, body=b"scale-01")
    expect(port, "/r/l1", 302, location=fixture_target(1))
    expect(port, f"/r/l{count}", 302, location=fixture_target(count))
    expect(port, "/r/missing", 404)
    expect(port, "/r/UPPER", 400)
    expect(port, "/r/", 400)
    expect(port, "/unknown", 404)
    expect(port, "/plain", 405, method="POST")
    expect(port, "/links", 400, method="POST", payload=b"bad")
    expect(port, "/links", 400, method="POST",
           payload=mutation("l1", "https://other.invalid/a"))


def parallel_reads(server, count, seed):
    """Independent deterministic per-request oracle, not a capacity benchmark."""
    def worker(number):
        rng = random.Random(seed + number)
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", server.port, timeout=5)) as conn:
            for _ in range(100):
                index = rng.randint(1, count)
                expect(server.port, f"/r/l{index}", 302,
                       location=fixture_target(index), conn=conn)
        return 100
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        return sum(pool.map(worker, range(8)))


def concurrent_publication(server, count):
    # Readers hit a stable key and the changing key; post-ack checks use a
    # fresh HTTP request. Old or new is legal only for overlapping reads.
    port = server.port
    barrier = threading.Barrier(5, timeout=10)
    old, new = fixture_target(1), TARGET + "changed"
    def reader():
        barrier.wait()
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", port, timeout=5)) as conn:
            for _ in range(100):
                status, target, _ = request(port, "/r/l1", conn=conn)
                require(status == 302 and target in (old, new), "Concurrent stale/invalid row")
                expect(port, f"/r/l{count}", 302,
                       location=fixture_target(count), conn=conn)
        return 200
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(reader) for _ in range(4)]
        barrier.wait()
        for i in range(10):
            target = new if i % 2 == 0 else old
            expect(port, "/links", 204, method="POST", payload=mutation("l1", target))
            expect(port, "/r/l1", 302, location=target)
        for future in futures:
            future.result(timeout=60)
    expect(port, "/links", 204, method="POST", payload=mutation("l1", new))
    expect(port, "/r/l1", 302, location=new)


def persistent_wire(binary, directory, profile, mode, count, policy="critical"):
    directory.mkdir()
    db = directory / "fixture.db"
    with Server(binary, directory / "initial", profile=profile, mode=mode,
                count=count, db=db, policy=policy) as server:
        wire_basics(server, count)
        concurrent_publication(server, count)
        expect(server.port, "/links", 204, method="POST",
               payload=mutation("l2", fixture_target(2), active=0))
        expect(server.port, "/r/l2", 404)
        expect(server.port, "/links", 204, method="POST",
               payload=mutation("expired", TARGET + "expired", expiry=1))
        expect(server.port, "/r/expired", 404)
        expect(server.port, "/links", 204, method="POST",
               payload=mutation("new", TARGET + "new"))
        expect(server.port, "/r/new", 302, location=TARGET + "new")
        server.crash()  # only this owned child, after acknowledgement
    with Server(binary, directory / "reopened", profile=profile, mode=mode,
                count=count, db=db, reopen=True, policy=policy) as server:
        expect(server.port, "/r/l1", 302, location=TARGET + "changed")
        expect(server.port, "/r/l2", 404)
        expect(server.port, "/r/expired", 404)
        expect(server.port, "/r/new", 302, location=TARGET + "new")
        expect(server.port, "/ready", 200, body=b"ready")
        metrics = expect(server.port, "/metrics", 200).decode("ascii")
        require(f"links {count + 2}\n" in metrics, "Duplicate or missing stored identity")
    # Independent SQLite oracle only after Pascal connection has closed.
    with contextlib.closing(sqlite3.connect(db.as_uri() + "?mode=ro", uri=True)) as conn:
        require(conn.execute("PRAGMA integrity_check").fetchone() == ("ok",),
                "SQLite integrity check failed")
        rows = dict((code, (target, expires, active)) for code, target, expires, active
                    in conn.execute("SELECT code,target,expires,active FROM links "
                                    "WHERE code IN ('l1','l2','new','expired')"))
        require(rows == {
            "l1": (TARGET + "changed", 0, 1),
            "l2": (fixture_target(2), 0, 0),
            "new": (TARGET + "new", 0, 1),
            "expired": (TARGET + "expired", 1, 1),
        }, "Independent SQL state mismatch")
        require(conn.execute("SELECT count(*) FROM links").fetchone()[0] == count + 2,
                "Unexpected SQL row count")
    return {"mode": mode, "policy": policy, "crash_after_ack": "PASS", "sql_oracle": "PASS"}


def smoke(binary, report, profile):
    directory = report / f"wire-{profile}"
    directory.mkdir()
    count = 10000
    rows = []
    for listeners, workers in ((1, 2), (2, 2), (4, 1)):
        with Server(binary, directory / f"memory-{listeners}x{workers}",
                    profile=profile, mode="memory", count=count,
                    listeners=listeners, workers=workers) as server:
            wire_basics(server, count)
            expect(server.port, "/links", 409, method="POST",
                   payload=mutation("l1", TARGET + "changed"))
            rows.append({"mode": "memory", "listeners": listeners, "workers": workers,
                         "oracle_reads": parallel_reads(server, count, 1701)})
    for mode in ("resident", "sqlite"):
        rows.append(persistent_wire(binary, directory / mode, profile, mode, count))
    (directory / "wire.json").write_text(json.dumps(rows, indent=2) + "\n")
    return rows


def sample_process(pid):
    result = {}
    try:
        for line in Path(f"/proc/{pid}/status").read_text().splitlines():
            field, _, value = line.partition(":")
            if field in ("VmRSS", "VmHWM", "Threads"):
                result[field] = int(value.split()[0])
        stat = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        result["cpu_seconds"] = (int(stat[11]) + int(stat[12])) / os.sysconf("SC_CLK_TCK")
    except (OSError, ValueError, IndexError):
        return None
    try:
        for line in Path(f"/proc/{pid}/smaps_rollup").read_text().splitlines():
            if line.startswith("Pss:"):
                result["Pss"] = int(line.split()[1])
                break
    except (OSError, ValueError, IndexError):
        pass
    try:
        for line in Path(f"/proc/{pid}/io").read_text().splitlines():
            field, _, value = line.partition(":")
            if field in ("read_bytes", "write_bytes", "rchar", "wchar"):
                result[field] = int(value.strip())
    except (OSError, ValueError):
        pass
    return result


def wrk_trial(server, wrk, directory, seconds, connections, threads, path, oracle=LUA):
    status = 200 if path == "/plain" else 302
    value = "scale-01" if status == 200 else fixture_target(1)
    args = [wrk, "-t", str(threads), "-c", str(connections), "-d", f"{seconds}s",
            "--latency", "--timeout", "5s", "-s", str(oracle),
            f"http://127.0.0.1:{server.port}{path}", "--", str(status), value]
    directory.mkdir()
    (directory / "command.json").write_text(json.dumps(args) + "\n")
    start = time.monotonic()
    cpu_before = os.times()
    samples = []
    with (directory / "wrk.log").open("w") as output:
        proc = subprocess.Popen(args, stdout=output, stderr=subprocess.STDOUT)
        try:
            while proc.poll() is None:
                require(time.monotonic() - start < seconds + 20, "wrk timeout")
                require(server.proc.poll() is None, "Server exited during load")
                samples.append({"elapsed": time.monotonic() - start,
                                "server": sample_process(server.proc.pid),
                                "client": sample_process(proc.pid)})
                time.sleep(0.25)
            require(proc.returncode == 0, "wrk exited with error")
        finally:
            if proc.poll() is None:
                proc.kill()
            proc.wait(timeout=10)
            (directory / "procfs.json").write_text(json.dumps(samples) + "\n")
    cpu_after = os.times()
    log = (directory / "wrk.log").read_text(errors="replace")
    matches = re.findall(r"^SCALE_RESULT (.+)$", log, re.MULTILINE)
    require(len(matches) == 1, "Missing/duplicate wrk Lua oracle result")
    fields = matches[0].split()
    require(len(fields) == 12, "Invalid wrk Lua result")
    n, checked, wrong, connect, read, write, http_status, timeout = map(int, fields[:8])
    elapsed, p50, p95, p99 = map(float, fields[8:])
    require(n > 0 and n == checked and wrong == 0 and
            connect + read + write + http_status + timeout == 0 and elapsed > 0,
            "wrk accounting or semantic error")
    server_samples = [x["server"] for x in samples if x["server"]]
    require(len(server_samples) >= 2, "Insufficient procfs samples")
    client_cpu = (cpu_after.children_user + cpu_after.children_system -
                  cpu_before.children_user - cpu_before.children_system)
    server_cpu = server_samples[-1]["cpu_seconds"] - server_samples[0]["cpu_seconds"]
    def peak(field):
        values = [x[field] for x in server_samples if field in x]
        return max(values) if values else None
    return {"responses": n, "checked": checked, "errors": 0, "seconds": elapsed,
            "correct_rps": n / elapsed, "p50_ms": p50 / 1000, "p95_ms": p95 / 1000,
            "p99_ms": p99 / 1000, "client_cpu_seconds": client_cpu,
            "server_cpu_sampled_seconds": server_cpu, "rss_peak_kib": peak("VmRSS"),
            "hwm_kib": peak("VmHWM"), "pss_sampled_peak_kib": peak("Pss"),
            "threads_sampled_peak": peak("Threads")}


def screening(binaries, report, args, result):
    wrk = shutil.which("wrk")
    if wrk is None:
        result["screen"] = "BLOCKED: wrk not installed; no installation attempted"
        return False
    # Same connection count, fixed hot key. Do not rank as open-loop capacity.
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                          capture_output=True, timeout=10).stdout
    rows = result.setdefault("screen_rows", [])
    configs = [(1, 4, "baseline", "async"), (2, 2, "baseline", "async"),
               (4, 1, "baseline", "async")]
    trials = [(c, endpoint) for c in configs for endpoint in ("/plain", "/r/l1")]
    trials.extend([((1, 4, "smooth", "async"), "/r/l1"),
                   ((1, 4, "affinity", "async"), "/r/l1"),
                   ((1, 4, "baseline", "sync"), "/r/l1")])
    count = 50000
    for number, (config, path) in enumerate(trials):
        listeners, workers, option, transport = config
        # Alternate profile order to reduce simple thermal/order bias.
        profiles = ("rtl", "server") if number % 2 == 0 else ("server", "rtl")
        for profile in profiles:
            directory = report / f"screen-{len(rows):02d}-{profile}"
            with Server(binaries[profile], directory, profile=profile, mode="memory",
                        count=count, listeners=listeners, workers=workers,
                        transport=transport, option=option) as server:
                wire_basics(server, count)
                wrk_trial(server, wrk, directory / "warmup", 10,
                          args.connections, args.client_threads, path)
                metrics = wrk_trial(server, wrk, directory / "measured", 20,
                                    args.connections, args.client_threads, path)
                wire_basics(server, count)
                row = dict(metrics, profile=profile, listeners=listeners, workers=workers,
                           option=option, transport=transport, endpoint=path,
                           connections=args.connections, client_threads=args.client_threads,
                           count=count, load="closed-loop-local-fixed-key")
                rows.append(row)
                (report / "screen.json").write_text(json.dumps(rows, indent=2) + "\n")
                with (report / "screen.csv").open("w", newline="") as out:
                    writer = csv.DictWriter(out, fieldnames=list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
                print(f"\033[32mPASS screening {profile} {config} {path}: "
                      f"{row['correct_rps']:.0f} RPS\033[0m", flush=True)
    result["screen"] = "PASS: local fixed-key screening only; not saturation"
    return True



def compare_storage(binaries, report, args, result):
    """Matched fixed-key control: isolate persistence lookup path before refactoring."""
    wrk = shutil.which("wrk")
    if wrk is None:
        result["compare"] = "BLOCKED: wrk not installed"
        return False
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                          capture_output=True, timeout=10).stdout
    rows = result.setdefault("compare_rows", [])
    count = 50000
    # 64 connections is the historical control. The requested budget adds
    # a higher-concurrency measurement without changing the server topology.
    for connections in sorted({64, args.connections}):
        for mode in ("memory", "resident", "sqlite"):
            profiles = ("rtl", "server") if len(rows) % 4 == 0 else ("server", "rtl")
            for profile in profiles:
                directory = report / f"compare-{len(rows):02d}-{mode}-{profile}"
                # Database stays in the owned report directory, outside the
                # Server subdirectory that Server.__enter__ creates itself.
                directory.mkdir()
                db = None if mode == "memory" else directory / "fixture.db"
                with Server(binaries[profile], directory / "server",
                            profile=profile, mode=mode, count=count, db=db,
                            listeners=1, workers=4) as server:
                    wire_basics(server, count)
                    wrk_trial(server, wrk, directory / "warmup", 10,
                              connections, args.client_threads, "/r/l1")
                    metrics = wrk_trial(server, wrk, directory / "measured", 20,
                                        connections, args.client_threads, "/r/l1")
                    wire_basics(server, count)
                row = dict(metrics, profile=profile, mode=mode, listeners=1, workers=4,
                           option="baseline", transport="async", endpoint="/r/l1",
                           connections=connections, client_threads=args.client_threads,
                           count=count, load="closed-loop-local-fixed-key")
                rows.append(row)
                (report / "compare.json").write_text(json.dumps(rows, indent=2) + "\n")
                with (report / "compare.csv").open("w", newline="") as out:
                    writer = csv.DictWriter(out, fieldnames=list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
                print(f"\033[32mPASS comparison {mode} {profile} c={connections}: "
                      f"{row['correct_rps']:.0f} RPS\033[0m", flush=True)
    result["compare"] = "PASS: local fixed-key storage comparison only"
    return True



def concurrent_smoke(binary, report, profile):
    directory = report / f"concurrent-{profile}"
    directory.mkdir()
    count = 10000
    rows = []
    for listeners, workers in ((1, 4), (2, 2)):
        with Server(binary, directory / f"memory-rw-{listeners}x{workers}",
                    profile=profile, mode="memory", count=count,
                    listeners=listeners, workers=workers, policy="rw") as server:
            wire_basics(server, count)
            expect(server.port, "/links", 409, method="POST",
                   payload=mutation("l1", TARGET + "changed"))
            rows.append({"mode": "memory", "policy": "rw", "listeners": listeners,
                         "workers": workers,
                         "oracle_reads": parallel_reads(server, count, 1701)})
    rows.append(persistent_wire(binary, directory / "resident-rw", profile,
                                "resident", count, policy="rw"))
    (directory / "wire.json").write_text(json.dumps(rows, indent=2) + "\n")
    return rows


def lock_screen(binaries, report, args, result):
    """Fixed-key exploratory A/B; no write load or lock-contention attribution."""
    wrk = shutil.which("wrk")
    if wrk is None:
        result["lock_screen"] = "BLOCKED: wrk not installed"
        return False
    rows = result.setdefault("lock_rows", [])
    for connections in sorted({64, args.connections}):
        for profile in ("rtl", "server"):
            policies = ("critical", "rw") if profile == "rtl" else ("rw", "critical")
            for policy in policies:
                directory = report / f"lock-{len(rows):02d}-{profile}-{policy}"
                directory.mkdir()
                with Server(binaries[profile], directory / "server", profile=profile,
                            mode="resident", count=50000, db=directory / "fixture.db",
                            listeners=1, workers=4, policy=policy) as server:
                    wire_basics(server, 50000)
                    wrk_trial(server, wrk, directory / "warmup", 10,
                              connections, args.client_threads, "/r/l1")
                    metrics = wrk_trial(server, wrk, directory / "measured", 20,
                                        connections, args.client_threads, "/r/l1")
                    wire_basics(server, 50000)
                rows.append(dict(metrics, policy=policy, profile=profile,
                                 connections=connections, client_threads=args.client_threads,
                                 mode="resident", count=50000, listeners=1, workers=4,
                                 load="closed-loop-local-fixed-key"))
                (report / "lock.json").write_text(json.dumps(rows, indent=2) + "\n")
                with (report / "lock.csv").open("w", newline="") as out:
                    writer = csv.DictWriter(out, fieldnames=list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
                print(f"\033[32mPASS lock screen {profile} {policy} c={connections}: "
                      f"{rows[-1]['correct_rps']:.0f} RPS\033[0m", flush=True)
    result["lock_screen"] = "PASS: exploratory fixed-key A/B only"
    return True



def click_wave(server, count=100):
    """Four producers; reconcile each received 302 with its server event ID."""
    port = server.port

    def producer(number):
        accepted = {}
        rejected = 0
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", port, timeout=5)) as conn:
            for i in range(count):
                key = 1 + number * count + i
                conn.request("GET", f"/r/l{key}")
                response = conn.getresponse()
                target = response.getheader("Location")
                event_id = response.getheader("X-Scale-Click-Id")
                response.read()
                if response.status == 302:
                    require(target == fixture_target(key), "Wrong click target")
                    require(event_id is not None and
                            re.fullmatch(r"[1-9]\d*:[1-9]\d*", event_id),
                            "Missing or invalid event identity")
                    require(event_id not in accepted, "Duplicate event ID")
                    accepted[event_id] = f"l{key}"
                else:
                    require(response.status == 503 and target is None and event_id is None,
                            "Incorrect analytics backpressure response")
                    rejected += 1
        return accepted, rejected

    accepted = {}
    rejected = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        for partial, failures in pool.map(producer, range(4)):
            require(not (accepted.keys() & partial.keys()), "Duplicate producer identity")
            accepted.update(partial)
            rejected += failures
    require(len(accepted) > 0 and len(accepted) + rejected == 4 * count,
            "Incomplete HTTP accounting")
    return accepted, rejected


def stored_clicks(path):
    with contextlib.closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as conn:
        require(conn.execute("PRAGMA integrity_check").fetchone() == ("ok",),
                "Analytics integrity check failed")
        result = {}
        for run, seq, code, occurred in conn.execute(
                "SELECT run_id,seq,code,occurred FROM clicks"):
            key = f"{run}:{seq}"
            require(key not in result and occurred > 0, "Invalid stored identity/time")
            result[key] = code
        runs = [r[0] for r in conn.execute("SELECT run_id FROM runs ORDER BY run_id")]
        return result, runs


def final_click_stats(server, accepted, rejected, capacity):
    log = server.log.read_text(errors="replace")
    require("ANALYTICS_FINAL\n" in log, "Missing final analytics accounting")
    stats = dict((k, int(v)) for k, v in
                 re.findall(r"^(click_\w+) (\d+)$",
                            log.split("ANALYTICS_FINAL\n", 1)[1], re.MULTILINE))
    require(stats.get("click_accepted") == len(accepted) and
            stats.get("click_committed") == len(accepted) and
            stats.get("click_rejected") == rejected and
            stats.get("click_pending") == 0 and stats.get("click_queued") == 0 and
            stats.get("click_unconfirmed") == 0 and stats.get("click_failed") == 0,
            "Final analytics accounting mismatch")
    require(0 < stats.get("click_peak", 0) <= capacity, "Admission bound exceeded")
    require(0 < stats.get("click_batches", 0) <= len(accepted), "Invalid batch count")
    return stats


def analytics_smoke(binary, report, profile):
    directory = report / f"analytics-{profile}"
    directory.mkdir()
    db = directory / "fixture.db"
    click_db = directory / "analytics.db"
    capacity = 32
    common = dict(profile=profile, mode="resident", count=10000, db=db,
                  policy="rw", listeners=1, workers=4,
                  click_db=click_db, click_capacity=capacity)
    with Server(binary, directory / "graceful", **common) as server:
        expect(server.port, "/r/missing", 404)
        expect(server.port, "/r/UPPER", 400)
        expect(server.port, "/plain", 200, body=b"scale-01")
        accepted, rejected = click_wave(server)
    stats = final_click_stats(server, accepted, rejected, capacity)
    stored, runs = stored_clicks(click_db)
    require(stored == accepted and runs == [1], "Graceful drain mismatch")
    with Server(binary, directory / "crashed", reopen=True, **common) as server:
        crash_accepted, crash_rejected = click_wave(server)
        server.crash()
    after, runs = stored_clicks(click_db)
    require(runs == [1, 2], "Run namespace mismatch after crash")
    require(all(after.get(k) == v for k, v in stored.items()), "Prior committed click lost")
    crash_stored = {k: v for k, v in after.items() if k not in stored}
    require(all(crash_accepted.get(k) == v for k, v in crash_stored.items()),
            "Unexpected click after process crash")
    # ASYNC may lose acknowledged RAM admissions. Zero loss is also allowed.
    with Server(binary, directory / "reopened", reopen=True, **common) as server:
        again, again_rejected = click_wave(server, 20)
    reopened_stats = final_click_stats(server, again, again_rejected, capacity)
    end, runs = stored_clicks(click_db)
    require(runs == [1, 2, 3] and not (again.keys() & after.keys()),
            "Reused event identity")
    require(end == dict(after, **again), "Restart/drain SQL mismatch")
    result = {"graceful_302": len(accepted), "graceful_503": rejected,
              "graceful_final": stats, "crash_302": len(crash_accepted),
              "crash_503": crash_rejected, "crash_persisted": len(crash_stored),
              "crash_unpersisted": len(crash_accepted) - len(crash_stored),
              "reopen_302": len(again), "reopen_503": again_rejected,
              "reopen_final": reopened_stats, "sql_oracle": "PASS"}
    (directory / "analytics.json").write_text(json.dumps(result, indent=2) + "\n")
    (directory / "http-ids.json").write_text(json.dumps({
        "graceful": accepted, "crashed": crash_accepted, "reopened": again},
        indent=2) + "\n")
    return result


def journal_rows(path):
    with contextlib.closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as conn:
        return {f"{run}:{seq}": code for run, seq, code in conn.execute(
            "SELECT run_id,seq,code FROM click_journal")}


def wait_window(server, phase):
    deadline = time.monotonic() + 4
    while time.monotonic() < deadline:
        require(server.proc.poll() is None, "Server exited before crash window")
        if f"DURABLE_WINDOW {phase}\n" in server.log.read_text(errors="replace"):
            return
        time.sleep(0.01)
    raise RuntimeError("Crash window not reached")


def durable_window(binary, directory, profile, phase, wait_policy="poll",
                   response_policy="blocking"):
    directory.mkdir()
    db = directory / "fixture.db"
    click_db = directory / "analytics.db"
    common = dict(profile=profile, mode="resident", count=10000, db=db,
                  policy="rw", listeners=1, workers=4,
                  click_db=click_db, click_capacity=32, wait_policy=wait_policy,
                  response_policy=response_policy)
    mode = "durable-before" if phase == 1 else "durable-after"
    observed = None
    def single_request(server):
        try:
            with contextlib.closing(http.client.HTTPConnection(
                    "127.0.0.1", server.port, timeout=5)) as conn:
                conn.request("GET", "/r/l7")
                response = conn.getresponse()
                result = (response.status, response.getheader("Location"),
                          response.getheader("X-Scale-Click-Id"))
                response.read()
                return result
        except (OSError, http.client.HTTPException):
            return None

    crashed_options = dict(common)
    bounded_probe = response_policy == "deferred" and phase == 1
    if bounded_probe:
        # One HTTP processing thread, one pending ticket, held journal commit.
        crashed_options.update(workers=1, click_capacity=1)
    with Server(binary, directory / "crashed", click_mode=mode, **crashed_options) as server:
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
            future = pool.submit(single_request, server)
            wait_window(server, phase)
            if bounded_probe:
                require(not future.done(), "Unexpected response before watermark")
                expect(server.port, "/health", 200, body=b"alive")
                with contextlib.closing(http.client.HTTPConnection(
                        "127.0.0.1", server.port, timeout=1)) as conn:
                    conn.request("GET", "/r/l8")
                    rejection = conn.getresponse()
                    require(rejection.status == 503 and rejection.getheader("Location") is None
                            and rejection.getheader("X-Scale-Click-Id") is None,
                            "Deferred admission bound/headers violated")
                    rejection.read()
                stats = capacity_metrics(server)
                require(stats["deferred_pending"] == stats["deferred_accepted"] ==
                        stats["deferred_peak"] == stats["deferred_rejected"] == 1 and
                        stats["click_accepted"] == 1 and stats["click_durable_seq"] == 0,
                        "Deferred bounded probe accounting")
                (directory / "bounded-probe.json").write_text(json.dumps(stats, indent=2) + "\n")
            if phase == 2:
                observed = future.result(timeout=3)
                require(observed == (302, fixture_target(7), "1:1"),
                        "ACK not observed after durable append")
            server.crash()
            if phase == 1:
                observed = future.result(timeout=6)
                require(observed is None, "Unexpected response before ACK boundary")
    require(journal_rows(click_db) == {"1:1": "l7"}, "Durable append missing")
    stored, runs = stored_clicks(click_db)
    require(stored == {} and runs == [1], "Sink already applied before crash")
    with Server(binary, directory / "reopened", reopen=True, click_mode="durable",
                **common) as server:
        expect(server.port, "/ready", 200, body=b"ready")
        accepted, rejected = click_wave(server, 10)
    final_click_stats(server, accepted, rejected, 32)
    stored, runs = stored_clicks(click_db)
    require(stored == {"1:1": "l7", **accepted} and runs == [1, 2],
            "Recovered sink identity mismatch")
    require(journal_rows(click_db) == {}, "Journal not drained after replay")
    return {"phase": phase, "ack_observed": observed is not None,
            "replayed": 1, "new_committed": len(accepted), "sql_oracle": "PASS",
            "bounded_probe": bounded_probe}


def durable_smoke(binary, report, profile):
    directory = report / f"durable-{profile}"
    directory.mkdir()
    db = directory / "fixture.db"
    click_db = directory / "analytics.db"
    common = dict(profile=profile, mode="resident", count=10000, db=db,
                  policy="rw", listeners=1, workers=4, click_mode="durable",
                  click_db=click_db, click_capacity=32)
    with Server(binary, directory / "graceful", **common) as server:
        accepted, rejected = click_wave(server)
    stats = final_click_stats(server, accepted, rejected, 32)
    stored, runs = stored_clicks(click_db)
    require(stored == accepted and runs == [1] and not journal_rows(click_db),
            "Durable graceful drain mismatch")
    with Server(binary, directory / "crashed", reopen=True, **common) as server:
        crash_accepted, crash_rejected = click_wave(server)
        server.crash()
    # ACK may precede sink application; union of journal and sink is authoritative.
    after, runs = stored_clicks(click_db)
    pending = journal_rows(click_db)
    require(runs == [1, 2], "Durable run namespace mismatch")
    require(all(after.get(k) == v for k, v in stored.items()), "Prior data lost")
    require(all(after.get(k, pending.get(k)) == v for k, v in crash_accepted.items()),
            "Acknowledged durable event lost")
    require({**after, **pending} == {**accepted, **crash_accepted},
            "Unexpected or missing durable identity in controlled wave")
    with Server(binary, directory / "reopened", reopen=True, **common) as server:
        again, again_rejected = click_wave(server, 20)
    final_click_stats(server, again, again_rejected, 32)
    end, runs = stored_clicks(click_db)
    require(end == {**accepted, **crash_accepted, **again} and runs == [1, 2, 3],
            "Durable replay/drain mismatch")
    require(not journal_rows(click_db), "Pending journal after drain")
    result = {"graceful_302": len(accepted), "graceful_503": rejected,
              "graceful_final": stats, "crash_302": len(crash_accepted),
              "crash_503": crash_rejected, "crash_journal_pending": len(pending),
              "crash_unpersisted": 0, "reopen_302": len(again),
              "reopen_503": again_rejected,
              "windows": [durable_window(binary, directory / f"window-{p}", profile, p)
                          for p in (1, 2)], "sql_oracle": "PASS"}
    (directory / "durable.json").write_text(json.dumps(result, indent=2) + "\n")
    (directory / "http-ids.json").write_text(json.dumps({
        "graceful": accepted, "crashed": crash_accepted, "reopened": again},
        indent=2) + "\n")
    return result


def observability_smoke(binary, report, profile):
    """Bounded functional check of D1 telemetry, not a capacity measurement."""
    results = {}
    for mode in ("off", "async", "durable"):
        directory = report / f"observe-{profile}-{mode}"
        directory.mkdir()
        click_db = None if mode == "off" else directory / "clicks.db"
        started = time.monotonic()
        samples = []
        with Server(binary, directory / "server", profile=profile,
                    mode="resident", count=10000, workers=4,
                    db=directory / "links.db", click_db=click_db,
                    click_capacity=64, click_mode=mode) as server:
            ready_seconds = time.monotonic() - started
            before = expect(server.port, "/metrics", 200).decode("ascii")
            (directory / "metrics-before.txt").write_text(before)
            def sample():
                samples.append({"elapsed_seconds": time.monotonic() - started,
                                "server": sample_process(server.proc.pid)})
            sample()
            try:
                if mode == "off":
                    for i in range(1, 33):
                        expect(server.port, f"/r/l{i}", 302, location=fixture_target(i))
                    require("click_" not in before, "OFF exposes analytics metrics")
                    accepted, rejected = {}, 0
                else:
                    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
                        future = pool.submit(click_wave, server, 100)
                        while not future.done():
                            sample()
                            time.sleep(0.1)
                        accepted, rejected = future.result()
                sample()
                after = expect(server.port, "/metrics", 200).decode("ascii")
                (directory / "metrics-after.txt").write_text(after)
            finally:
                (directory / "procfs.json").write_text(json.dumps(samples) + "\n")
        row = {"startup_to_ready_seconds": ready_seconds,
               "http_302": 32 if mode == "off" else len(accepted),
               "http_503": rejected, "samples": len(samples)}
        if click_db is not None:
            stored, runs = stored_clicks(click_db)
            require(stored == accepted and runs == [1], "D1 SQL/HTTP identity mismatch")
            stats = final_click_stats(server, accepted, rejected, 64)
            for total, maximum in (("append_us", "append_max_us"),
                                   ("apply_us", "apply_max_us"),
                                   ("wait_us", "wait_max_us")):
                require(stats["click_" + total] >= stats["click_" + maximum] >= 0,
                        "D1 invalid timing aggregates")
            require(1 <= stats["click_batch_max"] <= 128 and
                    stats["click_batch_max"] <= len(accepted) and
                    stats["click_batch_max"] * stats["click_batches"] >= len(accepted),
                    "D1 invalid batch maximum")
            require(stats["click_wait_failed"] == stats["click_wait_timeout"] == 0,
                    "Unexpected wait failure in D1 controlled wave")
            if mode == "durable":
                require(stats["click_wait_confirmed"] == len(accepted) and
                        stats["click_durable_seq"] == len(accepted),
                        "D1 durable confirmation mismatch")
                require(not journal_rows(click_db), "D1 journal not drained")
            else:
                require(all(stats["click_" + name] == 0 for name in
                            ("durable_seq", "wait_confirmed", "wait_us", "wait_max_us",
                             "apply_us", "apply_max_us")), "ASYNC durable telemetry nonzero")
            row["final_metrics"] = stats
        results[mode] = row
        print(f"PASS D1 telemetry {profile}/{mode}: {row['http_302']} redirects, "
              f"{rejected} refused", flush=True)
    return results


def capacity_metrics(server):
    content = expect(server.port, "/metrics", 200).decode("ascii")
    stats = {}
    for line in content.splitlines():
        key, value = line.split()
        require(key not in stats and re.fullmatch(r"\d+", value),
                "Malformed D2 metrics")
        stats[key] = int(value)
    require(stats.get("ready") == 1, "Catalog not ready")
    if server.analytics_mode != "off":
        require(stats["click_failed"] == 0, "Analytics worker failed")
    require(stats.get("deferred_errors", 0) == 0, "Deferred dispatcher failed")
    return stats


def capacity_drain(server):
    """Wait for zero pending and stable counters across two snapshots.

    Not a hard phase barrier: a request outstanding at driver exit may finish
    later. Final accounting explicitly allows unobserved completions.
    """
    started = time.monotonic()
    previous = None
    while time.monotonic() - started < 20:
        stats = capacity_metrics(server)
        if (stats.get("click_pending", 0) == stats.get("deferred_pending", 0) == 0
                and stats == previous):
            return stats, time.monotonic() - started
        previous = stats
        time.sleep(0.1)
    raise RuntimeError("D2 drain/stability timeout")


def parse_capacity(log):
    matches = re.findall(r"^SCALE_D2 (.+)$", log, re.MULTILINE)
    require(len(matches) == 1, "Missing/duplicate D2 Lua summary")
    fields = matches[0].split()
    require(len(fields) == 15, "Invalid D2 summary")
    n, checked, ok, refused, bad, maxseq, connect, read, write, status, timeout = (
        map(int, fields[:11]))
    elapsed, p50, p95, p99 = map(float, fields[11:])
    require(all(int(x) >= 0 for x in fields[:11]) and
            n > 0 and n == checked == ok + refused + bad and elapsed > 0 and
            0 <= p50 <= p95 <= p99 < float("inf"), "D2 response accounting mismatch")
    require(bad == 0 and status == refused, "D2 semantic/status oracle failure")
    return {"responses": n, "http_302": ok, "http_503": refused,
            "semantic_errors": bad, "max_observed_seq": maxseq,
            "connect_errors": connect, "read_errors": read, "write_errors": write,
            "timeout_errors": timeout, "wrk_status_errors": status,
            "transport_errors": connect + read + write + timeout,
            "seconds": elapsed, "correct_rps": ok / elapsed,
            "completed_rps": n / elapsed, "refused_rps": refused / elapsed,
            "refused_fraction": refused / n,
            "p50_ms": p50 / 1000, "p95_ms": p95 / 1000, "p99_ms": p99 / 1000}


def capacity_parser_selftest():
    valid = "SCALE_D2 10 10 8 2 0 8 0 0 0 2 0 2.0 10 20 30"
    row = parse_capacity(valid)
    require(row["correct_rps"] == 4 and row["refused_fraction"] == .2,
            "D2 parser arithmetic selftest")
    for invalid in (valid.replace("10 10", "10 9"),
                    valid.replace("8 2 0 8", "7 2 1 8"),
                    valid.replace("0 2 0 2.0", "0 0 0 2.0"), ""):
        try:
            parse_capacity(invalid)
        except RuntimeError:
            continue
        raise RuntimeError("D2 parser accepted invalid fixture")


def capacity_trial(server, wrk, directory, seconds, connections, threads,
                   distribution=None, seed=1701, mixed=False, after_load=None):
    directory.mkdir()
    mode = server.analytics_mode
    args = [wrk, "-t", str(threads), "-c", str(connections), "-d", f"{seconds}s",
            "--latency", "--timeout", "6s", "-s",
            str(ROOT / "labs" / LAB / "validate-capacity.lua"),
            f"http://127.0.0.1:{server.port}/r/l1", "--", mode, fixture_target(1)]
    if distribution is not None:
        require(distribution in ("uniform", "zipf"), "Unknown distribution")
        args[args.index("-s") + 1] = str(ROOT / "labs" / LAB / "validate-distribution.lua")
        args[-1:] = [distribution, str(server.count), str(seed)]
        if mixed:
            args.append("mixed")
    (directory / "command.json").write_text(json.dumps(args) + "\n")
    before = capacity_metrics(server)
    (directory / "before.json").write_text(json.dumps(before, indent=2) + "\n")
    samples = []
    start = time.monotonic()
    cpu_before = os.times()
    with (directory / "wrk.log").open("w") as output:
        proc = subprocess.Popen(args, stdout=output, stderr=subprocess.STDOUT)
        try:
            while proc.poll() is None:
                require(time.monotonic() - start < seconds + 30, "D2 wrk timeout")
                require(server.proc.poll() is None, "Server exited during D2 load")
                sample = {"elapsed": time.monotonic() - start,
                          "server": sample_process(server.proc.pid),
                          "client": sample_process(proc.pid)}
                try:
                    sample["metrics"] = capacity_metrics(server)
                except (OSError, http.client.HTTPException, RuntimeError) as exc:
                    sample["metrics_error"] = repr(exc)
                samples.append(sample)
                time.sleep(0.5)
            require(proc.returncode == 0, "D2 wrk exited with error")
        finally:
            if proc.poll() is None:
                proc.kill()
            proc.wait(timeout=10)
            (directory / "samples.json").write_text(json.dumps(samples) + "\n")
    cpu_after = os.times()
    if after_load is not None:
        after_load()  # stop the writer before stable drain
    raw_log = (directory / "wrk.log").read_text(errors="replace")
    row = parse_capacity(raw_log)
    if distribution is not None:
        match = re.findall(r"^SCALE_D4 (\d+) (\d+) (\d+) (\d+)$", raw_log, re.MULTILINE)
        require(len(match) == 1, "Missing distribution accounting")
        issued, rank1, top100, top1000 = map(int, match[0])
        require(issued >= row["responses"] > 0 and 0 <= rank1 <= top100 <= top1000 <= issued,
                "Invalid distribution accounting")
        # Broad sampler sanity bounds, not a statistical qualification.
        # Count generated requests (including any not completed by driver exit).
        if distribution == "uniform":
            probabilities = [min(k, server.count) / server.count for k in (1, 100, 1000)]
        else:
            harmonic = sum(1 / k for k in range(1, server.count + 1))
            probabilities = [sum(1 / i for i in range(1, min(k, server.count) + 1)) /
                             harmonic for k in (1, 100, 1000)]
        for actual, p in zip((rank1, top100, top1000), probabilities):
            tolerance = 8 * (p * (1 - p) / issued) ** 0.5 + 0.002
            require(abs(actual / issued - p) <= tolerance,
                    "Distribution generator outside broad sanity envelope")
        row.update(distribution=distribution, seed=seed, issued=issued,
                   rank1=rank1, top100=top100, top1000=top1000,
                   expected_rank_fractions=dict(zip(("rank1", "top100", "top1000"),
                                                   probabilities)))
    end, drain = capacity_drain(server)
    (directory / "drained.json").write_text(json.dumps(end, indent=2) + "\n")
    row["drain_to_stable_seconds"] = drain
    row["client_cpu_seconds"] = (cpu_after.children_user + cpu_after.children_system -
                                 cpu_before.children_user - cpu_before.children_system)
    server_samples = [s["server"] for s in samples if s["server"]]
    require(len(server_samples) >= 2, "Insufficient D2 procfs samples")
    def peak(field):
        values = [s[field] for s in server_samples if field in s]
        return max(values) if values else None
    def delta(field):
        if field in server_samples[0] and field in server_samples[-1]:
            return server_samples[-1][field] - server_samples[0][field]
        return None
    row.update(server_cpu_sampled_seconds=delta("cpu_seconds"),
               rss_peak_kib=peak("VmRSS"), hwm_kib=peak("VmHWM"),
               pss_sampled_peak_kib=peak("Pss"), threads_sampled_peak=peak("Threads"),
               read_bytes_sampled=delta("read_bytes"), write_bytes_sampled=delta("write_bytes"),
               metrics_samples=sum("metrics" in s for s in samples),
               metrics_sample_errors=sum("metrics_error" in s for s in samples))
    if mode != "off":
        counters = ("accepted", "committed", "rejected", "batches", "wait_confirmed",
                    "wait_failed", "wait_timeout", "wait_us", "append_us", "apply_us")
        row["counter_delta"] = {key: end["click_" + key] - before["click_" + key]
                                for key in counters}
        require(all(v >= 0 for v in row["counter_delta"].values()),
                "D2 counter regressed")
        d = row["counter_delta"]
        for key, total, denominator in (
                ("mean_batch", "committed", "batches"),
                ("mean_append_us", "append_us", "batches"),
                ("mean_apply_us", "apply_us", "batches"),
                ("mean_wait_us", "wait_us", "wait_confirmed")):
            den = d[denominator]
            if key == "mean_wait_us":
                den += d["wait_failed"] + d["wait_timeout"]
            row[key] = d[total] / den if den else None
        pending = [s["metrics"]["click_pending"] for s in samples if "metrics" in s]
        row["pending_sampled_peak"] = max(pending) if pending else None
        row["pending_sampled_first"] = pending[0] if pending else None
        row["pending_sampled_last"] = pending[-1] if pending else None
        row["run_peak_pending"] = end["click_peak"]
        row["run_max_batch"] = end["click_batch_max"]
        row["run_wait_max_us"] = end["click_wait_max_us"]
    # wrk is closed-loop, latency covers all responses, not successful 302 alone.
    # No sustainable-capacity or SLO pass claim from a single screening trial.
    row["latency_thresholds_met_all_responses"] = (
        row["p95_ms"] <= 10.5 and row["p99_ms"] <= 25)
    (directory / "result.json").write_text(json.dumps(row, indent=2) + "\n")
    return row


def capacity_sql(path, mode):
    """Streaming aggregate oracle: no Python dictionary of millions of events."""
    with contextlib.closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as conn:
        require(conn.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "D2 SQLite integrity failure")
        require(conn.execute("SELECT run_id FROM runs").fetchall() == [(1,)],
                "D2 run namespace mismatch")
        count, low, high, wrong = conn.execute(
            "SELECT count(*),coalesce(min(seq),0),coalesce(max(seq),0),"
            "coalesce(sum(CASE WHEN run_id<>1 OR code<>'l1' OR occurred<=0 "
            "THEN 1 ELSE 0 END),0) FROM clicks").fetchone()
        require(wrong == 0 and low == (1 if count else 0) and high == count,
                "D2 stored identity/payload range mismatch")
        # Primary key uniqueness + min/max/count in one namespace proves continuity.
        if mode == "durable":
            require(conn.execute("SELECT count(*) FROM click_journal").fetchone() == (0,),
                    "D2 journal not drained")
    return {"rows": count, "max_seq": high, "db_bytes": path.stat().st_size}


def capacity_screen(binaries, report, args, result, pool_screen=False, wait_screen=False):
    wrk = shutil.which("wrk")
    require(wrk is not None, "BLOCKED: wrk not installed")
    capacity_parser_selftest()
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT).stdout.strip()
    label = "D3B" if wait_screen else "D3A" if pool_screen else "D2"
    result_key = ("wait_screen" if wait_screen else
                  "pool_screen" if pool_screen else "capacity_screen")
    matrix = []
    if wait_screen:
        # Two repetitions per matched pair; reverse order in the second.
        for repeat in (1, 2):
            for connections in (64, 256):
                policies = ("poll", "event") if (repeat + connections // 64) % 2 == 0 else ("event", "poll")
                matrix.extend((connections, "rtl", "durable", 32, policy, repeat)
                              for policy in policies)
    elif pool_screen:
        # Keep RTL fixed; reverse the pool order in the second connection group.
        for connections, pools in ((64, (4, 8, 16, 32)),
                                   (256, (32, 16, 8, 4))):
            matrix.extend((connections, "rtl", "durable", w, "poll", 1) for w in pools)
    else:
        for c_index, connections in enumerate((64, 256)):
            profiles = ("rtl", "server") if c_index == 0 else ("server", "rtl")
            for p_index, profile in enumerate(profiles):
                modes = ("off", "async", "durable")
                shift = (c_index + p_index) % len(modes)
                matrix.extend((connections, profile, mode, 4, "poll", 1)
                              for mode in modes[shift:] + modes[:shift])
    result["capacity_protocol"] = {"mode": "closed-loop fixed key", "links": 50000,
                                   "warmup_seconds": 10, "measure_seconds": 20,
                                   "click_capacity": 4096, "lock": "critical",
                                   "listeners": 1,
                                   "workers": 32 if wait_screen else [4, 8, 16, 32] if pool_screen else 4,
                                   "wait_policies": ["poll", "event"] if wait_screen else ["poll"],
                                   "tls": False, "generator": "loopback",
                                   "client_threads": args.client_threads,
                                   "matrix": matrix}
    rows = result[result_key] = []
    for connections, profile, mode, workers, wait_policy, repeat in matrix:
        require(shutil.disk_usage(report).free >= 2 * 1024**3,
                "D2 safety preflight: less than 2 GiB free")
        directory = report / (f"{label.lower()}-{connections}-{profile}-{mode}-w{workers}"
                              f"-{wait_policy}-r{repeat}" if wait_screen else
                              f"{label.lower()}-{connections}-{profile}-{mode}-w{workers}")
        directory.mkdir()
        click_db = None if mode == "off" else directory / "clicks.db"
        with Server(binaries[profile], directory / "server", profile=profile,
                    mode="resident", count=50000, workers=workers,
                    db=directory / "links.db", click_db=click_db,
                    click_capacity=4096, click_mode=mode, wait_policy=wait_policy) as server:
            warm = capacity_trial(server, wrk, directory / "warmup", 10,
                                  connections, args.client_threads)
            measured = capacity_trial(server, wrk, directory / "measured", 20,
                                      connections, args.client_threads)
        row = dict(measured, mode=mode, profile=profile, connections=connections,
                   warmup=warm, workers=workers, wait_policy=wait_policy, repeat=repeat,
                   linux_processing_threads_expected=workers - 1)
        if click_db is not None:
            stats = dict((k, int(v)) for k, v in re.findall(
                r"^(click_\w+) (\d+)$",
                server.log.read_text(errors="replace").split("ANALYTICS_FINAL\n", 1)[1],
                re.MULTILINE))
            sql = capacity_sql(click_db, mode)
            require(stats["click_accepted"] == stats["click_committed"] == sql["rows"] and
                    stats["click_pending"] == stats["click_queued"] ==
                    stats["click_unconfirmed"] == stats["click_failed"] ==
                    stats["click_waiting"] == 0,
                    "D2 final drain accounting mismatch")
            require(0 <= stats["click_peak"] <= 4096 and
                    0 <= stats["click_batch_max"] <= 128,
                    "D2 capacity/batch bound violated")
            observed = warm["http_302"] + measured["http_302"]
            refused = warm["http_503"] + measured["http_503"]
            require(max(warm["max_observed_seq"], measured["max_observed_seq"]) <= sql["max_seq"],
                    "D2 observed identity outside persisted sequence")
            confirmed = stats["click_accepted"]
            uncertain = 0
            if mode == "durable":
                confirmed = stats["click_wait_confirmed"]
                uncertain = stats["click_wait_failed"] + stats["click_wait_timeout"]
                require(stats["click_durable_seq"] == sql["max_seq"] and
                        confirmed + uncertain == sql["rows"],
                        "D2 durable final watermark/wait accounting mismatch")
            require(observed <= confirmed and refused <= stats["click_rejected"] + uncertain,
                    "D2 observed responses exceed server accounting")
            row.update(final_metrics=stats, sql=sql,
                       confirmed_not_observed_302=confirmed - observed,
                       server_uncertain_waits=uncertain,
                       server_rejections_not_observed_or_uncertain=(
                           stats["click_rejected"] + uncertain - refused))
        else:
            require(warm["http_503"] == measured["http_503"] == 0,
                    "OFF unexpectedly refused")
        rows.append(row)
        (report / (result_key + ".json")).write_text(json.dumps(rows, indent=2) + "\n")
        print(f"{label} {profile}/{mode} c={connections} pool={workers} "
              f"wait={wait_policy} repeat={repeat}: "
              f"{row['correct_rps']:.1f} correct/s, {row['http_503']} HTTP 503, "
              f"p99(all)={row['p99_ms']:.3f} ms, "
              f"transport_errors={row['transport_errors']}", flush=True)
    require(len(rows) == (8 if pool_screen or wait_screen else 12), "Incomplete screening matrix")
    result["V4_capacity"] = "SCREEN EXECUTED / not qualified"
    # Preserve overload observations but do not label them functional failures.
    result["screen_transport_errors"] = sum(
        r["transport_errors"] + r["warmup"]["transport_errors"] for r in rows)
    result["screen_uncertain_waits"] = sum(r.get("server_uncertain_waits", 0) for r in rows)


def mixed_lock_trial(server, wrk, directory, seconds, threads, initial_target):
    """One paced writer and wrk readers of l1. Only the writer mutates l1."""
    directory.mkdir()
    stop = threading.Event()
    entered = threading.Event()
    history = []
    rate = 50
    def writer():
        target = initial_target
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", server.port, timeout=5)) as conn:
            entered.set()
            while not stop.is_set():
                started = time.monotonic()
                target = TARGET + "changed" if target == fixture_target(1) else fixture_target(1)
                expect(server.port, "/links", 204, method="POST",
                       payload=mutation("l1", target), conn=conn)
                ack = time.monotonic()
                # Single writer: no subsequent mutation until this read completes.
                expect(server.port, "/r/l1", 302, location=target, conn=conn)
                checked = time.monotonic()
                history.append({"started": started, "ack": ack, "checked": checked,
                                "target": target, "mutation_ms": (ack-started)*1000,
                                "post_ack_ms": (checked-ack)*1000})
                stop.wait(max(0, 1/rate - (checked-started)))
        return target
    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
        future = pool.submit(writer)
        try:
            require(entered.wait(5), "Mixed writer did not start")
            metrics = wrk_trial(server, wrk, directory / "reads", seconds,
                                64, threads, "/r/l1",
                                oracle=ROOT / "labs" / LAB / "validate-mixed-lock.lua")
        finally:
            stop.set()
            try:
                final_target = future.result(timeout=12)
            finally:
                (directory / "writes.json").write_text(json.dumps(history, indent=2) + "\n")
    require(len(history) >= 1, "Writer made no progress")
    expect(server.port, "/r/l1", 302, location=final_target)
    # Writer runs just before/after wrk. Keep its own timing denominator.
    elapsed = history[-1]["checked"] - history[0]["started"]
    latencies = sorted(x["mutation_ms"] for x in history)
    def percentile(p):
        return latencies[max(0, (len(latencies)*p + 99)//100 - 1)]
    gaps = [b["ack"] - a["ack"] for a, b in zip(history, history[1:])]
    metrics.update(writer_acks=len(history), writer_post_ack_checks=len(history),
                   writer_span_seconds=elapsed, writer_ack_rps=len(history)/max(elapsed, 1e-9),
                   writer_target_max_rps=rate,
                   writer_p50_ms=percentile(50), writer_p95_ms=percentile(95),
                   writer_p99_ms=percentile(99), writer_max_ms=max(latencies),
                   writer_max_inter_ack_seconds=max(gaps) if gaps else None,
                   final_target=final_target)
    (directory / "result.json").write_text(json.dumps(metrics, indent=2) + "\n")
    return metrics


def mixed_lock_screen(binary, report, args, result):
    wrk = shutil.which("wrk")
    require(wrk is not None, "BLOCKED: wrk not installed")
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT).stdout.strip()
    result["mixed_lock_protocol"] = {"allocator": "rtl", "analytics": "off",
        "links": 50000, "connections": 64, "listeners": 1, "workers": 4,
        "warmup_seconds": 5, "measure_seconds": 10, "writer_target_max_rps": 50,
        "client_threads": args.client_threads, "workload": "local fixed mutable l1",
        "repetitions": 2}
    rows = result["mixed_lock_screen"] = []
    for repeat, policies in ((1, ("critical", "rw")), (2, ("rw", "critical"))):
        for policy in policies:
            directory = report / f"d3c-{policy}-r{repeat}"
            directory.mkdir()
            db = directory / "fixture.db"
            with Server(binary, directory / "server", profile="rtl",
                        mode="resident", count=50000, db=db, policy=policy,
                        workers=4) as server:
                expect(server.port, "/r/l1", 302, location=fixture_target(1))
                warm = mixed_lock_trial(server, wrk, directory / "warmup",
                                        5, args.client_threads, fixture_target(1))
                measured = mixed_lock_trial(server, wrk, directory / "measured",
                                            10, args.client_threads, warm["final_target"])
                stats = capacity_metrics(server)
                require(stats["mutations"] == warm["writer_acks"] + measured["writer_acks"],
                        "Writer counter mismatch")
                expect(server.port, "/r/l50000", 302, location=fixture_target(50000))
            with contextlib.closing(sqlite3.connect(db.as_uri() + "?mode=ro", uri=True)) as conn:
                require(conn.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                        "Mixed lock DB integrity")
                require(conn.execute("SELECT count(*) FROM links").fetchone() == (50000,),
                        "Mixed lock row count")
                require(conn.execute("SELECT target,expires,active FROM links WHERE code='l1'").fetchone()
                        == (measured["final_target"], 0, 1), "Final persisted target mismatch")
            row = dict(measured, warmup=warm, policy=policy, repeat=repeat,
                       final_metrics=stats, sql_oracle="PASS")
            rows.append(row)
            (report / "mixed-lock-screen.json").write_text(json.dumps(rows, indent=2) + "\n")
            print(f"D3C {policy} r{repeat}: {row['correct_rps']:.0f} reads/s, "
                  f"{row['writer_ack_rps']:.1f} writes/s, "
                  f"writer p99={row['writer_p99_ms']:.3f} ms, "
                  f"reader p99={row['p99_ms']:.3f} ms", flush=True)
    require(len(rows) == 4, "Incomplete mixed lock matrix")
    result["V4_capacity"] = "MIXED LOCK SCREEN EXECUTED / not qualified"


def deferred_final(server):
    log = server.log.read_text(errors="replace")
    require("DEFERRED_FINAL\n" in log and "ANALYTICS_FINAL\n" in log,
            "Missing deferred final accounting")
    stats = dict((k, int(v)) for k, v in re.findall(
        r"^((?:click|deferred)_\w+) (\d+)$", log, re.MULTILINE))
    require(stats["deferred_pending"] == stats["deferred_errors"] ==
            stats["click_pending"] == stats["click_queued"] ==
            stats["click_waiting"] == stats["click_failed"] ==
            stats["click_unconfirmed"] == 0, "Deferred drain failed")
    require(stats["deferred_accepted"] == stats["click_accepted"] ==
            stats["click_committed"] ==
            stats["deferred_attempt_302"] + stats["deferred_attempt_503"],
            "Deferred accepted/attempt accounting mismatch")
    require(stats["deferred_attempt_302"] == stats["click_wait_confirmed"] and
            stats["deferred_attempt_503"] ==
            stats["click_wait_failed"] + stats["click_wait_timeout"],
            "Deferred ACK attempt mismatch")
    require(stats["click_durable_seq"] == stats["click_accepted"],
            "Deferred watermark not drained")
    return stats


def deferred_wave(binary, directory):
    directory.mkdir()
    click_db = directory / "clicks.db"
    heap = directory / "heaptrc.log"
    with Server(binary, directory / "server", profile="rtl", mode="resident",
                count=10000, db=directory / "links.db", workers=4,
                click_db=click_db, click_capacity=64, click_mode="durable",
                response_policy="deferred", heaptrc_path=heap) as server:
        # A client may close before reading. Admission is not assumed.
        with socket.create_connection(("127.0.0.1", server.port), timeout=1) as sock:
            sock.sendall(b"GET /r/l9999 HTTP/1.1\r\nHost: localhost\r\n\r\n")
        accepted, rejected = click_wave(server, 20)
        expect(server.port, "/health", 200, body=b"alive")
        capacity_drain(server)
    stats = deferred_final(server)
    stored, runs = stored_clicks(click_db)
    extra = {k: v for k, v in stored.items() if k not in accepted}
    require(runs == [1] and not journal_rows(click_db) and
            all(stored.get(k) == v for k, v in accepted.items()) and
            len(extra) <= 1 and all(v == "l9999" for v in extra.values()) and
            len(stored) == stats["click_committed"] and rejected == 0 and
            stats["deferred_attempt_503"] == 0,
            "Deferred wave/closed-client identity mismatch")
    require(heap.is_file() and re.search(r"\b0\s+unfreed memory blocks", heap.read_text()),
            "Deferred live server HeapTrc gate failed")
    row = {"http_ids": accepted, "closed_client_extra": extra,
           "final_metrics": stats, "heaptrc": "PASS", "sql_oracle": "PASS"}
    (directory / "result.json").write_text(json.dumps(row, indent=2) + "\n")
    return row


def deferred_screen(binaries, report, args, result):
    wrk = shutil.which("wrk")
    require(wrk is not None, "BLOCKED: wrk not installed")
    capacity_parser_selftest()
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT).stdout.strip()
    result["deferred_protocol"] = {"allocator": "rtl", "pool": 4,
        "connections": 64, "links": 50000, "click_capacity": 4096,
        "warmup_seconds": 5, "measure_seconds": 10, "wait_policy": "poll",
        "generator": "loopback closed-loop fixed l1", "client_threads": args.client_threads}
    rows = result["deferred_screen"] = []
    for response_policy in ("blocking", "deferred"):
        directory = report / f"d3d-{response_policy}"
        directory.mkdir()
        click_db = directory / "clicks.db"
        with Server(binaries["rtl"], directory / "server", profile="rtl",
                    mode="resident", count=50000, workers=4,
                    db=directory / "links.db", click_db=click_db,
                    click_capacity=4096, click_mode="durable",
                    response_policy=response_policy) as server:
            warm = capacity_trial(server, wrk, directory / "warmup", 5,
                                  64, args.client_threads)
            measured = capacity_trial(server, wrk, directory / "measured", 10,
                                      64, args.client_threads)
        stats = dict((k, int(v)) for k, v in re.findall(
            r"^(click_\w+) (\d+)$",
            server.log.read_text(errors="replace").split("ANALYTICS_FINAL\n", 1)[1],
            re.MULTILINE))
        sql = capacity_sql(click_db, "durable")
        require(stats["click_accepted"] == stats["click_committed"] == sql["rows"] ==
                stats["click_durable_seq"] and stats["click_pending"] ==
                stats["click_queued"] == stats["click_unconfirmed"] ==
                stats["click_waiting"] == stats["click_failed"] == 0,
                "Deferred screen final SQL/accounting mismatch")
        require(0 <= stats["click_peak"] <= 4096 and
                0 <= stats["click_batch_max"] <= 128, "Screen capacity/batch bound")
        confirmed = stats["click_wait_confirmed"]
        uncertain = stats["click_wait_failed"] + stats["click_wait_timeout"]
        require(confirmed + uncertain == sql["rows"], "Screen confirmation accounting")
        observed = warm["http_302"] + measured["http_302"]
        refused = warm["http_503"] + measured["http_503"]
        require(max(warm["max_observed_seq"], measured["max_observed_seq"]) <= sql["max_seq"]
                and observed <= confirmed, "Observed ID/count outside durable state")
        dispatcher = {}
        if response_policy == "deferred":
            dispatcher = deferred_final(server)
            require(dispatcher["deferred_peak"] <= 4096, "Dispatcher bound exceeded")
        require(refused <= stats["click_rejected"] + uncertain +
                dispatcher.get("deferred_rejected", 0), "Screen 503 accounting")
        row = dict(measured, response_policy=response_policy, warmup=warm,
                   final_metrics=stats, dispatcher=dispatcher, sql=sql,
                   confirmed_not_observed_302=confirmed-observed,
                   server_uncertain_waits=uncertain)
        rows.append(row)
        (report / "deferred-screen.json").write_text(json.dumps(rows, indent=2) + "\n")
        print(f"D3D {response_policy}: {row['correct_rps']:.1f} correct/s, "
              f"503={row['http_503']}, p99(all)={row['p99_ms']:.3f} ms, "
              f"batch={row['mean_batch']}", flush=True)
    require(len(rows) == 2, "Incomplete deferred screen")
    result["V4_capacity"] = "DEFERRED SCREEN EXECUTED / not qualified"


def distribution_wave(server, seed):
    """Exact per-request oracle, separate from wrk's concurrent domain check."""
    keys = [1, server.count] + random.Random(seed).sample(range(2, server.count), 62)
    accepted = {}
    def worker(part):
        rows = {}
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", server.port, timeout=5)) as conn:
            for k in part:
                conn.request("GET", f"/r/l{k}")
                response = conn.getresponse()
                target = response.getheader("Location")
                event_id = response.getheader("X-Scale-Click-Id")
                response.read()
                require(response.status == 302 and target == fixture_target(k) and
                        event_id is not None and re.fullmatch(r"1:[1-9]\d*", event_id),
                        "Exact distributed read oracle failed")
                require(event_id not in rows, "Duplicate event identity")
                rows[event_id] = f"l{k}"
        return rows
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        for rows in pool.map(worker, [keys[i::4] for i in range(4)]):
            require(not (accepted.keys() & rows.keys()), "Duplicate wave identity")
            accepted.update(rows)
    require(len(accepted) == 64, "Incomplete exact wave")
    return accepted


def distributed_sql(click_db, catalog_db, count, accepted, mutable_target=None):
    with contextlib.closing(sqlite3.connect(click_db.as_uri() + "?mode=ro", uri=True)) as conn:
        require(conn.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "Distributed click DB integrity")
        require(conn.execute("SELECT run_id FROM runs").fetchall() == [(1,)],
                "Distributed run namespace")
        n, low, high, wrong = conn.execute(
            "SELECT count(*),coalesce(min(seq),0),coalesce(max(seq),0),"
            "coalesce(sum(CASE WHEN run_id<>1 OR occurred<=0 OR "
            "code<>'l'||CAST(substr(code,2) AS INTEGER) OR "
            "CAST(substr(code,2) AS INTEGER) NOT BETWEEN 1 AND ? "
            "THEN 1 ELSE 0 END),0) FROM clicks", (count,)).fetchone()
        require(wrong == 0 and low == 1 and high == n, "Distributed click range")
        for identity, code in accepted.items():
            seq = int(identity.split(":")[1])
            require(conn.execute("SELECT code FROM clicks WHERE run_id=1 AND seq=?",
                                 (seq,)).fetchone() == (code,), "Exact wave SQL mismatch")
        require(conn.execute("SELECT count(*) FROM click_journal").fetchone() == (0,),
                "Distributed journal not drained")
    with contextlib.closing(sqlite3.connect(catalog_db.as_uri() + "?mode=ro", uri=True)) as conn:
        require(conn.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "Distributed catalog integrity")
        rows, wrong = conn.execute(
            "SELECT count(*),coalesce(sum(CASE WHEN code<>'l'||CAST(substr(code,2) AS INTEGER) "
            "OR CAST(substr(code,2) AS INTEGER) NOT BETWEEN 1 AND ? "
            "OR target<>(CASE WHEN code='l1' THEN ? ELSE "
            "'https://example.invalid/v1/'||substr(code,2) END) "
            "OR expires<>0 OR active<>1 THEN 1 ELSE 0 END),0) FROM links",
            (count, mutable_target or fixture_target(1))).fetchone()
        require(rows == count and wrong == 0, "Distributed catalog state mismatch")
    return {"rows": n, "max_seq": high, "catalog_rows": rows,
            "click_db_bytes": click_db.stat().st_size,
            "catalog_db_bytes": catalog_db.stat().st_size, "exact_wave_ids": len(accepted)}


def distribution_screen(binary, report, args, result):
    wrk = shutil.which("wrk")
    require(wrk is not None, "BLOCKED: wrk not installed")
    capacity_parser_selftest()
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT).stdout.strip()
    result["distribution_protocol"] = {"allocator": "rtl", "analytics": "durable",
        "response_policy": "deferred", "wait_policy": "poll", "policy": "rw",
        "pool": 4, "connections": 64, "click_capacity": 4096,
        "warmup_seconds": 5, "measure_seconds": 10, "client_threads": args.client_threads,
        "catalog_sizes": [50000, 1000000], "zipf_exponent": 1,
        "warmup_seed": 1701, "measured_seed": 2701, "wave_seed": 3701,
        "generator": "loopback closed-loop"}
    rows = result["distribution_screen"] = []
    for count, distributions in ((50000, ("uniform", "zipf")),
                                 (1000000, ("zipf", "uniform"))):
        for distribution in distributions:
            require(shutil.disk_usage(report).free >= 2 * 1024**3, "Less than 2 GiB free")
            directory = report / f"d4a-{count}-{distribution}"
            directory.mkdir()
            click_db, catalog_db = directory / "clicks.db", directory / "links.db"
            started = time.monotonic()
            with Server(binary, directory / "server", profile="rtl", mode="resident",
                        count=count, db=catalog_db, workers=4, policy="rw",
                        click_db=click_db, click_capacity=4096, click_mode="durable",
                        response_policy="deferred") as server:
                startup = time.monotonic() - started
                accepted = distribution_wave(server, 3701)
                (directory / "exact-wave.json").write_text(json.dumps(accepted, indent=2) + "\n")
                capacity_drain(server)
                warm = capacity_trial(server, wrk, directory / "warmup", 5, 64,
                                      args.client_threads, distribution, 1701)
                measured = capacity_trial(server, wrk, directory / "measured", 10, 64,
                                          args.client_threads, distribution, 2701)
            stats = deferred_final(server)
            sql = distributed_sql(click_db, catalog_db, count, accepted)
            require(stats["click_committed"] == sql["rows"] and
                    stats["click_durable_seq"] == sql["max_seq"] and
                    0 <= stats["click_peak"] <= 4096 and
                    0 <= stats["deferred_peak"] <= 4096 and
                    0 <= stats["click_batch_max"] <= 128, "D4A final accounting/bounds")
            observed = len(accepted) + warm["http_302"] + measured["http_302"]
            refused = warm["http_503"] + measured["http_503"]
            confirmed = stats["deferred_attempt_302"]
            uncertain = stats["deferred_attempt_503"]
            require(max(warm["max_observed_seq"], measured["max_observed_seq"]) <= sql["max_seq"]
                    and observed <= confirmed and
                    refused <= stats["click_rejected"] + stats["deferred_rejected"] + uncertain,
                    "D4A observed responses outside durable accounting")
            row = dict(measured, catalog_count=count, startup_seconds=startup, warmup=warm,
                       final_metrics=stats, sql=sql, confirmed_not_observed_302=confirmed-observed,
                       server_uncertain_waits=uncertain)
            rows.append(row)
            (report / "distribution-screen.json").write_text(json.dumps(rows, indent=2) + "\n")
            print(f"D4A {count} {distribution}: {row['correct_rps']:.1f} correct/s, "
                  f"p99(all)={row['p99_ms']:.3f} ms, 503={row['http_503']}, "
                  f"top100={row['top100']/row['issued']:.4f}", flush=True)
    require(len(rows) == 4, "Incomplete D4A matrix")
    result["V4_capacity"] = "DISTRIBUTION SCREEN EXECUTED / not qualified"


def paced_writer_trial(server, directory, initial_target, run):
    """One writer; bounded rate; exact post-ACK read before next mutation."""
    directory.mkdir()
    stop = threading.Event()
    entered = threading.Event()
    history = []
    rate = 50
    alternate = TARGET + "v2/1"

    def writer():
        target = initial_target
        with contextlib.closing(http.client.HTTPConnection(
                "127.0.0.1", server.port, timeout=5)) as conn:
            entered.set()
            while not stop.is_set():
                started = time.monotonic()
                target = alternate if target == fixture_target(1) else fixture_target(1)
                expect(server.port, "/links", 204, method="POST",
                       payload=mutation("l1", target), conn=conn)
                ack = time.monotonic()
                conn.request("GET", "/r/l1")
                response = conn.getresponse()
                location = response.getheader("Location")
                event_id = response.getheader("X-Scale-Click-Id")
                response.read()
                require(response.status == 302 and location == target and
                        event_id is not None and re.fullmatch(r"1:[1-9]\d*", event_id),
                        "Mixed writer post-ACK visibility/ID failed")
                checked = time.monotonic()
                history.append({"started": started, "ack": ack, "checked": checked,
                                "target": target, "event_id": event_id,
                                "mutation_ms": (ack-started)*1000,
                                "post_ack_ms": (checked-ack)*1000})
                stop.wait(max(0, 1/rate - (checked-started)))
        return target

    with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
        future = pool.submit(writer)
        def finish():
            stop.set()
            return future.result(timeout=12)
        try:
            require(entered.wait(5), "Mixed writer did not start")
            metrics = run(finish)
        finally:
            try:
                final_target = finish()
            finally:
                (directory / "writes.json").write_text(json.dumps(history, indent=2) + "\n")
    require(history, "Mixed writer made no progress")
    ids = {x["event_id"]: "l1" for x in history}
    require(len(ids) == len(history), "Duplicate writer ID")
    latencies = sorted(x["mutation_ms"] for x in history)
    post = sorted(x["post_ack_ms"] for x in history)
    def pct(values, p):
        return values[max(0, (len(values)*p + 99)//100 - 1)]
    elapsed = history[-1]["checked"] - history[0]["started"]
    gaps = [b["ack"] - a["ack"] for a, b in zip(history, history[1:])]
    metrics.update(writer_acks=len(history), writer_ack_rps=len(history)/max(elapsed, 1e-9),
                   writer_span_seconds=elapsed, writer_p95_ms=pct(latencies,95),
                   writer_p99_ms=pct(latencies,99), writer_max_ms=max(latencies),
                   writer_post_ack_p99_ms=pct(post,99),
                   writer_max_inter_ack_seconds=max(gaps) if gaps else None,
                   final_target=final_target)
    (directory / "result.json").write_text(json.dumps(metrics, indent=2) + "\n")
    return metrics, ids


def merge_ids(destination, source):
    require(not (destination.keys() & source.keys()), "Duplicate observed event identity")
    destination.update(source)


def mixed_durable_screen(binary, report, args, result):
    wrk = shutil.which("wrk")
    require(wrk is not None, "BLOCKED: wrk not installed")
    capacity_parser_selftest()
    result["wrk_version"] = subprocess.run([wrk, "--version"], text=True,
                                            stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT).stdout.strip()
    result["mixed_durable_protocol"] = {"catalog": 1000000, "distribution": "zipf1",
        "allocator": "rtl", "analytics": "durable", "response": "deferred",
        "pool": 4, "connections": 64, "writer_target_max_rps": 50,
        "warmup_seconds": 5, "measure_seconds": 10, "repetitions": 2}
    rows = result["mixed_durable_screen"] = []
    for repeat, policies in ((1, ("critical", "rw")), (2, ("rw", "critical"))):
        for policy in policies:
            require(shutil.disk_usage(report).free >= 2 * 1024**3, "Less than 2 GiB free")
            directory = report / f"d4b-{policy}-r{repeat}"
            directory.mkdir()
            click_db, catalog_db = directory / "clicks.db", directory / "links.db"
            with Server(binary, directory / "server", profile="rtl", mode="resident",
                        count=1000000, db=catalog_db, workers=4, policy=policy,
                        click_db=click_db, click_capacity=4096, click_mode="durable",
                        response_policy="deferred") as server:
                accepted = distribution_wave(server, 3701)
                (directory / "exact-wave.json").write_text(json.dumps(accepted, indent=2) + "\n")
                capacity_drain(server)
                warm, ids = paced_writer_trial(server, directory / "warmup", fixture_target(1),
                    lambda finish: capacity_trial(server, wrk, directory / "warmup" / "reads",
                        5, 64, args.client_threads, "zipf", 1701, mixed=True, after_load=finish))
                merge_ids(accepted, ids)
                measured, ids = paced_writer_trial(server, directory / "measured", warm["final_target"],
                    lambda finish: capacity_trial(server, wrk, directory / "measured" / "reads",
                        10, 64, args.client_threads, "zipf", 2701, mixed=True, after_load=finish))
                merge_ids(accepted, ids)
                require(capacity_metrics(server)["mutations"] ==
                        warm["writer_acks"] + measured["writer_acks"], "D4B mutation count")
            stats = deferred_final(server)
            sql = distributed_sql(click_db, catalog_db, 1000000, accepted, measured["final_target"])
            require(stats["click_committed"] == sql["rows"] and
                    stats["click_durable_seq"] == sql["max_seq"] and
                    stats["click_peak"] <= 4096 and stats["deferred_peak"] <= 4096 and
                    stats["click_batch_max"] <= 128, "D4B final accounting/bounds")
            observed = len(accepted) + warm["http_302"] + measured["http_302"]
            refused = warm["http_503"] + measured["http_503"]
            confirmed = stats["deferred_attempt_302"]
            uncertain = stats["deferred_attempt_503"]
            require(max(warm["max_observed_seq"], measured["max_observed_seq"]) <= sql["max_seq"]
                    and observed <= confirmed and refused <= stats["click_rejected"] +
                    stats["deferred_rejected"] + uncertain, "D4B response accounting")
            row = dict(measured, policy=policy, repeat=repeat, warmup=warm,
                       final_metrics=stats, sql=sql, confirmed_not_observed_302=confirmed-observed,
                       server_uncertain_waits=uncertain)
            rows.append(row)
            (report / "mixed-durable-screen.json").write_text(json.dumps(rows, indent=2) + "\n")
            print(f"D4B {policy} r{repeat}: {row['correct_rps']:.1f} reads/s, "
                  f"p99={row['p99_ms']:.3f} ms, writer={row['writer_ack_rps']:.1f}/s, "
                  f"writer p99={row['writer_p99_ms']:.3f} ms", flush=True)
    require(len(rows) == 4, "Incomplete D4B matrix")
    return rows


def rate_phase(server, directory, rate, seconds, seed):
    from scale_01_rate import run_rate
    directory.mkdir()
    before = capacity_metrics(server)
    proc_before = sample_process(server.proc.pid)
    def sample():
        return {"server": sample_process(server.proc.pid), "metrics": capacity_metrics(server)}
    with (directory / "observed.tsv").open("w", buffering=262144) as output:
        row = asyncio.run(run_rate(server.port, server.count, rate, seconds, seed, output, sample))
    end, drain = capacity_drain(server)
    proc_after = sample_process(server.proc.pid)
    row["server_before"] = proc_before
    row["server_after"] = proc_after
    row["metrics_before"] = before
    row["metrics_after"] = end
    row["drain_to_stable_seconds"] = drain
    counters = row["counts"]
    (directory / "result.json").write_text(json.dumps(row, indent=2) + "\n")
    # Semantic failure is not an overload observation.
    require(counters.get("semantic",0) == 0 and counters.get("protocol",0) == 0,
            "D5 exact HTTP oracle failure")
    uncertain = (end["click_wait_failed"] - before["click_wait_failed"] +
                 end["click_wait_timeout"] - before["click_wait_timeout"])
    accepted = end["click_accepted"] - before["click_accepted"]
    confirmed = end["click_wait_confirmed"] - before["click_wait_confirmed"]
    require(counters.get("ok",0) <= confirmed <= accepted and
            accepted == end["click_committed"] - before["click_committed"] and
            confirmed + uncertain == accepted, "D5 phase durable accounting")
    require(end["deferred_pending"] == end["click_pending"] == 0, "D5 drain")
    require(counters.get("refused",0) <=
            end["deferred_rejected"] - before["deferred_rejected"] +
            end["click_rejected"] - before["click_rejected"] + uncertain,
            "D5 refusal accounting")
    samples = [s for s in row["samples"] if "metrics" in s and 0 <= s["elapsed"] < seconds]
    errors = sum("sample_error" in s for s in row["samples"])
    def stable(field):
        if len(samples) < 6:
            return False
        series = [field(s) for s in samples]
        n = len(series)//3
        # Compare first/last third means with explicit noise allowance.
        return sum(series[-n:])/n - sum(series[:n])/n <= max(4, .10*max(series))
    backlog = (stable(lambda s:s["queue"]) and
               stable(lambda s:s["metrics"]["click_pending"]) and
               stable(lambda s:s["metrics"]["deferred_pending"]))
    row.update(server_uncertain_waits=uncertain, confirmed_not_observed_302=confirmed-counters.get("ok",0),
               backlog_stable_screen=backlog, metrics_sample_errors=errors)
    row["rate_gate_pass"] = (counters.get("ok",0) == row["offered"] and
        uncertain == errors == 0 and backlog and row["p95_ms"] is not None and
        row["p95_ms"] <= 10.5 and row["p99_ms"] <= 25)
    (directory / "result.json").write_text(json.dumps(row, indent=2) + "\n")
    print(f"D5 {directory.name}: offered={rate}/s, useful={row['correct_rps']:.1f}/s, "
          f"p95={row['p95_ms']} ms, p99={row['p99_ms']} ms, "
          f"gate={'PASS' if row['rate_gate_pass'] else 'FAIL'}, counts={counters}", flush=True)
    # Samples and histograms stay in per-phase artifacts; avoid duplicating them in summary.
    return {k:v for k,v in row.items() if k not in
            ("samples","latency_histogram_0p1ms","good_latency_histogram_0p1ms")}


def exact_rate_sql(click_db, observed_files, expected):
    with contextlib.closing(sqlite3.connect(click_db.as_uri() + "?mode=ro", uri=True)) as conn:
        conn.execute("CREATE TEMP TABLE observed(seq INTEGER PRIMARY KEY, code TEXT NOT NULL)")
        def records(path):
            with path.open() as source:
                for line in source:
                    seq, rank = map(int,line.split())
                    yield seq, f"l{rank}"
        for path in observed_files:
            conn.executemany("INSERT INTO observed VALUES (?,?)", records(path))
        require(conn.execute("SELECT count(*) FROM observed").fetchone() == (expected,),
                "D5 observed ID count/duplicate mismatch")
        require(conn.execute(
            "SELECT count(*) FROM observed o LEFT JOIN main.clicks c "
            "ON c.run_id=1 AND c.seq=o.seq WHERE c.seq IS NULL OR c.code<>o.code"
            ).fetchone() == (0,), "D5 exact ID-to-payload reconciliation failed")
    return expected


def select_d4b_policy(rows):
    eligible = []
    for policy in ("critical", "rw"):
        group = [r for r in rows if r["policy"] == policy]
        if len(group) == 2 and all(r["http_503"] == r["transport_errors"] ==
                r["warmup"]["http_503"] == r["warmup"]["transport_errors"] ==
                r["server_uncertain_waits"] == 0 and
                r["writer_ack_rps"] > 0 and r["warmup"]["writer_ack_rps"] > 0
                for r in group):
            paced = all(min(r["writer_ack_rps"], r["warmup"]["writer_ack_rps"]) >= 40
                        for r in group)
            eligible.append((not paced, max(r["p99_ms"] for r in group),
                             -min(r["correct_rps"] for r in group), policy))
    require(eligible, "No D4B finalist: errors/refusals or no writer progress")
    return min(eligible)[3]


def rate_qualification(binary, report, args, result, policy):
    directory = report / "d5"
    directory.mkdir()
    click_db, catalog_db = directory / "clicks.db", directory / "links.db"
    full = args.d5_full
    warm_seconds, repeat_seconds, soak_seconds = (15,60,600) if full else (5,20,60)
    result["d5_protocol"] = {"catalog":1000000, "distribution":"zipf1", "allocator":"rtl",
        "policy":policy, "mode":"durable", "response":"deferred", "wait":"poll",
        "workers":4, "connections":64, "queue":4096, "client_queue":256,
        "workload":"read-only; mixed writer separately tested in D4B",
        "generator":"stdlib asyncio local intended-start", "full_duration":full,
        "warmup_seconds":warm_seconds, "repeat_seconds":repeat_seconds,
        "soak_seconds":soak_seconds, "rates":[2000,4000,6000,8000],
        "scope":"loopback shared host; no isolated/remote-generator qualification"}
    phases = result["d5_phases"] = []
    candidate = None
    repeats_pass = False
    soak_pass = False
    with Server(binary, directory / "server", profile="rtl", mode="resident",
                count=1000000, db=catalog_db, workers=4, policy=policy,
                click_db=click_db, click_capacity=4096, click_mode="durable",
                response_policy="deferred") as server:
        def phase(name, rate, seconds, seed):
            require(shutil.disk_usage(report).free >= 2 * 1024**3, "Less than 2 GiB free")
            row = rate_phase(server, directory / name, rate, seconds, seed)
            row["name"] = name
            phases.append(row)
            (directory / "phases.json").write_text(json.dumps(phases, indent=2) + "\n")
            return row
        # Ramp stops at the first failing measured rate. Warmup is retained,
        # not used for SLO classification, but semantic faults always fail.
        for rate in (2000,4000,6000,8000):
            phase(f"ramp-{rate}-warm",rate,5,1701)
            row = phase(f"ramp-{rate}",rate,10,2701)
            if not row["rate_gate_pass"]:
                break
            candidate = rate
        if candidate is None:
            phase("ramp-1000-warm",1000,5,1701)
            if phase("ramp-1000",1000,10,2701)["rate_gate_pass"]:
                candidate = 1000
        result["d5_initial_rate"] = candidate
        rate_candidates = []
        if candidate is not None:
            rate_candidates.append(candidate)
            fallback = max(250, candidate // 2)
            if fallback < candidate:
                rate_candidates.append(fallback)
        rate_attempts = []
        selected_rate = None
        for rate_index, rate in enumerate(rate_candidates):
            passed = []
            for repeat in range(1,4):
                phase(f"repeat-{rate}-{repeat}-warm",rate,warm_seconds,
                      1701 + rate_index * 100 + repeat)
                passed.append(phase(f"repeat-{rate}-{repeat}",rate,repeat_seconds,
                                    2701 + rate_index * 100 + repeat)["rate_gate_pass"])
                if not passed[-1]:
                    break  # fail-fast; try one lower rate instead
            this_repeats_pass = len(passed) == 3 and all(passed)
            this_soak_pass = False
            if this_repeats_pass:
                phase(f"soak-{rate}-warm",rate,warm_seconds,4701 + rate_index)
                this_soak_pass = phase(f"soak-{rate}",rate,soak_seconds,
                                       5701 + rate_index)["rate_gate_pass"]
            rate_attempts.append({"rate":rate, "repeat_gates":passed,
                                  "repeats_pass":this_repeats_pass,
                                  "soak_pass":this_soak_pass})
            if this_repeats_pass and this_soak_pass:
                selected_rate = rate
                repeats_pass = True
                soak_pass = True
                break
        candidate = selected_rate
        result["d5_rate_attempts"] = rate_attempts
        result["d5_selected_rate"] = selected_rate
    stats = deferred_final(server)
    sql = distributed_sql(click_db,catalog_db,1000000,{})
    observed = sum(row["counts"].get("ok",0) for row in phases)
    matched = exact_rate_sql(click_db,[directory / row["name"] / "observed.tsv" for row in phases],observed)
    require(stats["click_committed"] == sql["rows"] and
            stats["click_durable_seq"] == sql["max_seq"] and
            stats["deferred_attempt_302"] >= matched and
            stats["deferred_peak"] <= 4096 and stats["click_peak"] <= 4096 and
            stats["click_batch_max"] <= 128, "D5 final SQL/bounds")
    result["d5_final"] = {"metrics":stats, "sql":sql, "exact_observed_ids":matched,
        "confirmed_not_observed_302":stats["deferred_attempt_302"]-matched,
        "repeats_pass":repeats_pass, "soak_pass":soak_pass}
    if repeats_pass and soak_pass:
        result["V4_capacity"] = ("LOCAL FULL-DURATION RATE GATE PASS / isolation NOT QUALIFIED"
                                 if full else "LOCAL SHORT RATE GATE PASS / full duration NOT RUN")
    else:
        result["V4_capacity"] = "NO LOCAL RATE QUALIFIED / capacity NOT QUALIFIED"
    return repeats_pass and soak_pass


def archive(report):
    """Stage in the same directory, validate, publish without clobbering."""
    target = report.parent / (report.name + ".tar.xz")
    checksum_path = target.with_suffix(target.suffix + ".sha256")
    require(not target.exists() and not checksum_path.exists(), "Evidence already exists")
    # Keep the original report on every failure. Unique staging directory avoids
    # exposing a partially written final archive to readers.
    with tempfile.TemporaryDirectory(prefix=".scale-evidence-", dir=report.parent) as stage:
        temporary = Path(stage) / target.name
        temporary_checksum = Path(stage) / checksum_path.name
        with tarfile.open(temporary, "w:xz") as tar:
            tar.add(report, arcname=report.name)
        with tarfile.open(temporary, "r:xz") as tar:
            member = tar.extractfile(f"{report.name}/result.json")
            require(member is not None, "Archive missing result")
            with member:
                require(member.read() == (report / "result.json").read_bytes(),
                        "Archive result mismatch")
            tar.getmembers()
        checksum = digest(temporary)
        temporary_checksum.write_text(f"{checksum}  {target.name}\n")
        # Hard links publish complete files atomically, without replacement.
        # If the second publication fails the original report and archive remain.
        os.link(temporary, target)
        require(digest(target) == checksum, "Published archive digest mismatch")
        os.link(temporary_checksum, checksum_path)
    print(f"EVIDENCE {target}\nSHA256 {checksum}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", choices=("smoke", "screen", "compare", "concurrency", "lock-screen", "analytics", "durable", "observability", "capacity-screen", "pool-screen", "wait-screen", "mixed-lock-screen", "deferred-screen", "distribution-screen", "vertical-final", "rate-final"), default="smoke")
    parser.add_argument("--d5-full", action="store_true", help="Full 3x60s and 600s soak")
    parser.add_argument("--d5-policy", choices=("critical", "rw"), help="Explicit finalist for standalone rate-final")
    parser.add_argument("--connections", type=int, default=64)
    parser.add_argument("--client-threads", type=int, default=2)
    args = parser.parse_args()
    require(not args.d5_full or args.profile in ("vertical-final","rate-final"), "--d5-full requires a D5 profile")
    require((args.d5_policy is not None) == (args.profile == "rate-final"),
            "--d5-policy is required only for standalone rate-final")
    require(1 <= args.client_threads <= 16 and
            args.client_threads <= args.connections <= 4096, "Invalid load budget")
    require(args.profile != "capacity-screen" or args.client_threads <= 64,
            "D2 client threads exceed minimum connections")
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    timestamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    campaign = ("SCALE-01D5" if args.profile == "rate-final" else
                "SCALE-01D4B-D5" if args.profile == "vertical-final" else
                "SCALE-01D4A" if args.profile == "distribution-screen" else
                "SCALE-01D3D" if args.profile == "deferred-screen" else
                "SCALE-01D3C" if args.profile == "mixed-lock-screen" else
                "SCALE-01D3B" if args.profile == "wait-screen" else
                "SCALE-01D3A" if args.profile == "pool-screen" else
                "SCALE-01D2" if args.profile == "capacity-screen" else
                "SCALE-01D1" if args.profile == "observability" else
                "SCALE-01C2" if args.profile == "durable" else
                "SCALE-01C1" if args.profile == "analytics" else
                "SCALE-01B" if args.profile in ("concurrency", "lock-screen") else "SCALE-01A")
    report = Path(tempfile.mkdtemp(prefix=f"{campaign}-{args.profile}-{timestamp}-",
                                   dir=EVIDENCE))
    result = {"campaign": campaign, "profile": args.profile,
              "status": "NOT RUN", "V3_analytics": "NOT RUN",
              "V3_durable": "NOT RUN",
              "V4_capacity": "NOT RUN / not qualified",
              "native": {}, "wire": {}, "binaries": {}}
    rc = 1
    try:
        with (EVIDENCE / "parallel-build.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            require(not capture("git", "status", "--porcelain"), "Working tree not clean")
            env = dict(os.environ)
            upstream = Path(env["MORMOT_DIR"]).resolve()
            revision = capture("git", "-C", str(upstream), "rev-parse", "HEAD")
            require(not capture("git", "-C", str(upstream), "status", "--porcelain",
                                "--untracked-files=no"), "Upstream modified")
            require(env.get("LAB_MORMOT_SHA", revision) == revision, "Pin mismatch")
            env["LAB_MORMOT_SHA"] = revision
            env["LAB_SQLITE_MODE"] = "dynamic"
            result.update({"labs_sha": capture("git", "rev-parse", "HEAD"),
                           "mormot_sha": revision,
                           "fpc": capture(env.get("FPC_BIN", "fpc"), "-iV"),
                           "kernel": platform.release(), "machine": platform.machine(),
                           "cpu_affinity": sorted(os.sched_getaffinity(0)),
                           "sqlite_oracle_version": sqlite3.sqlite_version})
            require(result["fpc"] == "3.2.5", "Expected FPC 3.2.5")
            binaries = {}
            # D3C changes only the external driver; D3B already qualified Pascal.
            build_profiles = (("rtl",) if campaign in ("SCALE-01D3C", "SCALE-01D4A", "SCALE-01D4B-D5", "SCALE-01D5") else
                              ("debug", "rtl") if campaign == "SCALE-01D3D" else
                              ("debug", "rtl", "server"))
            for profile in build_profiles:
                binary = build(report, profile, env)
                binaries[profile] = binary
                result["binaries"][profile] = digest(binary)
                if campaign not in ("SCALE-01D4A", "SCALE-01D4B-D5", "SCALE-01D5"):
                    result["native"][profile] = native_suite(binary, report, profile, env)
                else:
                    result["native"][profile] = "NOT RERUN: unchanged Pascal; D3D historical gate"
            # Same release binaries are used for independent wire and screening.
            if campaign == "SCALE-01D3C":
                result["wire"]["rtl"] = [persistent_wire(binaries["rtl"], report / f"wire-{policy}",
                                                         "rtl", "resident", 10000, policy)
                                         for policy in ("critical", "rw")]
            elif campaign in ("SCALE-01D4A", "SCALE-01D4B-D5", "SCALE-01D5"):
                result["wire"]["rtl"] = "Targeted exact HTTP/SQL checks in workload cells"
            elif campaign == "SCALE-01D3D":
                result["wire"]["debug_deferred"] = deferred_wave(binaries["debug"], report / "deferred-wave")
            else:
                for profile in ("rtl", "server"):
                    result["wire"][profile] = smoke(binaries[profile], report, profile)
            if campaign in ("SCALE-01B", "SCALE-01C1", "SCALE-01C2"):
                result["concurrent_wire"] = {p: concurrent_smoke(binaries[p], report, p)
                                             for p in ("rtl", "server")}
            if campaign in ("SCALE-01C1", "SCALE-01C2"):
                result["analytics"] = {p: analytics_smoke(binaries[p], report, p)
                                       for p in ("rtl", "server")}
                result["V3_analytics"] = "PASS: local ASYNC functional scope only"
            if campaign == "SCALE-01C2":
                result["durable"] = {p: durable_smoke(binaries[p], report, p)
                                     for p in ("rtl", "server")}
                result["V3_durable"] = "PASS: local process-crash/replay scope only"
            if campaign == "SCALE-01D1":
                result["observability"] = {p: observability_smoke(binaries[p], report, p)
                                           for p in ("rtl", "server")}
            result["status"] = f"PASS: local functional {campaign} only"
            rc = 0
            if args.profile == "screen" and not screening(binaries, report, args, result):
                rc = 3
            if args.profile == "compare" and not compare_storage(binaries, report, args, result):
                rc = 3
            if args.profile == "lock-screen" and not lock_screen(binaries, report, args, result):
                rc = 3
            if campaign == "SCALE-01D5":
                result["d5_policy"] = args.d5_policy
                qualified = rate_qualification(binaries["rtl"], report, args, result, args.d5_policy)
                result["status"] = result["V4_capacity"]
                if not qualified:
                    rc = 3
            if campaign == "SCALE-01D4B-D5":
                rows = mixed_durable_screen(binaries["rtl"], report, args, result)
                result["d4b_status"] = "SCREEN COMPLETE"
                policy = select_d4b_policy(rows)
                result["d5_policy"] = policy
                print(f"D5 finalist lock: {policy}", flush=True)
                qualified = rate_qualification(binaries["rtl"], report, args, result, policy)
                result["status"] = result["V4_capacity"]
                if not qualified:
                    rc = 3
            if campaign == "SCALE-01D4A":
                distribution_screen(binaries["rtl"], report, args, result)
                result["status"] = "DISTRIBUTION SCREEN COMPLETE / capacity NOT QUALIFIED"
            if campaign == "SCALE-01D3D":
                result["deferred_crash_windows"] = []
                for phase in (1, 2):
                    check = durable_window(binaries["rtl"], report / f"deferred-crash-{phase}",
                                           "rtl", phase, response_policy="deferred")
                    result["deferred_crash_windows"].append(check)
                deferred_screen(binaries, report, args, result)
                result["status"] = "DEFERRED LOCAL SPIKE COMPLETE / capacity NOT QUALIFIED"
            if campaign == "SCALE-01D3C":
                mixed_lock_screen(binaries["rtl"], report, args, result)
                result["status"] = "MIXED LOCK SCREEN COMPLETE / capacity NOT QUALIFIED"
            if campaign == "SCALE-01D3B":
                windows = report / "event-crash-windows"
                windows.mkdir()
                result["event_crash_windows"] = []
                for profile in ("rtl", "server"):
                    for phase in (1, 2):
                        check = durable_window(binaries[profile],
                                               windows / f"{profile}-{phase}",
                                               profile, phase, wait_policy="event")
                        result["event_crash_windows"].append(dict(check, profile=profile))
            if campaign in ("SCALE-01D2", "SCALE-01D3A", "SCALE-01D3B"):
                capacity_screen(binaries, report, args, result,
                                pool_screen=campaign == "SCALE-01D3A",
                                wait_screen=campaign == "SCALE-01D3B")
                result["status"] = "SCREEN COMPLETE / capacity NOT QUALIFIED"
    except BaseException as exc:
        result["status"] = "FAIL or BLOCKED"
        result["error"] = repr(exc)
        print(f"\033[31m{result['error']}\033[0m", file=sys.stderr)
        rc = 1
    finally:
        (report / "result.json").write_text(json.dumps(result, indent=2) + "\n")
        archive(report)
        print(json.dumps(result, indent=2), flush=True)
    return rc


if __name__ == "__main__":
    sys.exit(main())
