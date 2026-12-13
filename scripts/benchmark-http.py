#!/usr/bin/env python3
"""Run the bounded Lab 15/16 HTTP release matrix against the Lab 13 fixture."""

from __future__ import annotations

import argparse
from array import array
from collections import Counter
from contextlib import contextmanager
import csv
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
import fcntl
import hashlib
import http.client
import json
import multiprocessing
import os
from pathlib import Path
import runpy
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
LAB = "13-api-contract-v1"
EVIDENCE = ROOT / "build" / "evidence"
ALLOCATORS = ("rtl", "fpcx64mm")
OPTIONS = ("baseline", "intern", "smooth", "affinity", "nostats")
ERRORS = ("connect_error", "write_error", "read_error", "timeout",
          "wrong_status", "wrong_body")
TIMEOUT = 2.0
STRESS = runpy.run_path(str(ROOT / "scripts" / "stress-lab14.py"))
SERVICE_PATH = STRESS["SERVICE_PATH"]
ASSET_PATH = STRESS["ASSET_PATHS"][0]
MAX_BODY = STRESS["MAX_BODY_BYTES"]


@dataclass(frozen=True)
class Case:
    lab: str
    allocator: str
    transport: str
    workers: int
    option: str = "baseline"


class LoadAborted(RuntimeError):
    """The owning pool must be shut down before attempting another case."""


def screens(mode, workers):
    if mode in ("both", "15"):
        for allocator in ALLOCATORS:
            for transport in ("sync", "async"):
                for count in workers:
                    yield Case("15", allocator, transport, count)
    if mode in ("both", "16"):
        for allocator in ALLOCATORS:
            for option in OPTIONS:
                yield Case("16", allocator, "async", min(4, workers[-1]), option)


def capture(*args, cwd=ROOT):
    return subprocess.check_output(args, cwd=cwd, text=True, timeout=15).strip()


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def write_json(path, data):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(data, indent=2, allow_nan=False) + "\n")
    temporary.replace(path)


def release_binary(allocator):
    base = ROOT / "build" / "benchmarks"
    if allocator == "fpcx64mm":
        base = base / "mm" / allocator
    return base / LAB / LAB


def read_link_map(path, allocator):
    # Some linkers also echo input unit filenames in discarded sections.
    # Require the allocator's actual GetMem symbol in the linked image.
    lines = path.read_text(errors="replace").splitlines()
    addresses = [line.strip() for line in lines if line.lstrip().startswith("0x")
                 and int(line.split()[0], 16) != 0]
    native = [line for line in addresses if "MORMOT.CORE.FPCX64MM_$$__GETMEM$" in line.upper()]
    init = [line for line in addresses if "MORMOT.CORE.FPCX64MM_$$_INIT$" in line.upper()]
    rtl = [line for line in addresses if "SYSTEM_$$_SYSGETMEM$" in line.upper()]
    expected = allocator == "fpcx64mm"
    if bool(native) != expected or bool(init) != expected or not rtl:
        raise ValueError(f"{allocator}: unexpected allocator symbols in {path.name}")
    return {"fpcx64mm_getmem": native, "fpcx64mm_init": init, "rtl_sysgetmem": rtl}


def build_release(allocator, work, report, env, say):
    command = ["bash", str(ROOT / "scripts" / "build-labs.sh"), LAB]
    compiler_env = dict(env, LAB_BUILD_PROFILE="benchmark", LAB_MEMORY_MANAGER=allocator)
    binary = release_binary(allocator)
    link_map = binary.with_suffix(".map")
    binary.unlink(missing_ok=True)
    link_map.unlink(missing_ok=True)
    started = time.monotonic()
    with (report / f"build-{allocator}.log").open("w") as log:
        print(shlex.join(command), file=log, flush=True)
        result = subprocess.run(command, cwd=work, env=compiler_env, stdout=log,
                                stderr=subprocess.STDOUT, timeout=180, check=False)
    build = {"exit_code": result.returncode, "seconds": time.monotonic() - started,
             "jobs": 1, "profile": "benchmark", "allocator": allocator,
             "sqlite_mode": compiler_env.get("LAB_SQLITE_MODE", "dynamic"),
             "log": f"build-{allocator}.log"}
    if result.returncode != 0:
        raise RuntimeError(f"release build {allocator} exited {result.returncode}")
    build["link_map"] = read_link_map(link_map, allocator)
    owned = work / allocator
    shutil.copy2(binary, owned)
    build["sha256"] = digest(owned)
    say(f"PASS release build {allocator} ({build['seconds']:.1f} s)", 32)
    return owned, build


def ephemeral_port(used=()):
    for _ in range(32):
        with socket.socket() as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
            if port >= 1024 and port not in used:
                return port
    raise RuntimeError("no unused ephemeral loopback port")


def stop_server(proc):
    try:
        proc.communicate(input=b"\n" if proc.poll() is None else None, timeout=8)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.communicate(timeout=5)
        raise RuntimeError("Lab 13 ignored stdin shutdown and was killed") from None
    if proc.returncode != 0:
        raise RuntimeError(f"Lab 13 exited {proc.returncode}")


@contextmanager
def serve(binary, case, directory, row, used_ports=()):
    port = ephemeral_port(used_ports)
    command = [str(binary), str(port), case.transport, str(case.workers), case.option]
    ready = (f"READY lab13 127.0.0.1:{port} transport={case.transport} "
             f"workers={case.workers} options={case.option}")
    row.update(port=port, command=command)
    log_path = directory / "server.log"
    env = os.environ.copy()
    env.pop("HEAPTRC", None)
    with log_path.open("wb") as log:
        proc = subprocess.Popen(command, cwd=directory, env=env, stdin=subprocess.PIPE,
                                stdout=log, stderr=subprocess.STDOUT)
        failure = None
        try:
            deadline = time.monotonic() + 12
            while ready not in log_path.read_text(errors="replace").splitlines():
                if proc.poll() is not None:
                    raise RuntimeError(f"Lab 13 exited during startup ({proc.returncode})")
                if time.monotonic() >= deadline:
                    raise RuntimeError("Lab 13 did not publish its owned READY line")
                time.sleep(0.025)
            yield proc, port
        except BaseException as exc:
            failure = exc
            raise
        finally:
            try:
                stop_server(proc)
            except (OSError, RuntimeError, subprocess.SubprocessError) as exc:
                row["shutdown_failure"] = str(exc)
                if failure is None:
                    raise
            finally:
                row["server_exit_code"] = proc.returncode


def connection(port):
    return http.client.HTTPConnection("127.0.0.1", port, timeout=TIMEOUT)


def probe(port):
    """Reuse the Lab 14 stress oracle and check the deterministic edge-01 DTO."""
    responses = {}
    conn = connection(port)
    try:
        for path in (SERVICE_PATH, ASSET_PATH):
            conn.request("GET", path, headers={"Accept": "application/json"})
            with conn.getresponse() as response:
                body = response.read(MAX_BODY + 1)
                STRESS["check_response"](path, response.status, body)
                if (response.getheader("Cache-Control") != "no-store"
                    or response.getheader("Content-Type") != "application/json; charset=utf-8"):
                    raise ValueError(f"{path}: unexpected response headers")
                responses[path] = body
        asset = json.loads(responses[ASSET_PATH])
        fields = ("liveness", "functionalHealth", "adminMode", "lastObservedAtMs")
        if tuple(asset[field] for field in fields) != ("alive", "healthy", "enabled", 1763913600000):
            raise ValueError("edge-01: unexpected deterministic fixture values")
        return responses
    finally:
        conn.close()


def load_connection(port, expected, start, deadline):
    conn = connection(port)
    counts = Counter()
    latencies = array("Q")
    time.sleep(max(0, start - time.monotonic()))
    cpu_start = time.process_time()
    try:
        while time.monotonic() < deadline:
            began = time.perf_counter_ns()
            counts["attempts"] += 1
            stage = "connect_error"
            try:
                if conn.sock is None:
                    conn.connect()
                    counts["connections_opened"] += 1
                else:
                    counts["connection_reuses"] += 1
                stage = "write_error"
                conn.request("GET", ASSET_PATH, headers={"Accept": "application/json"})
                stage = "read_error"
                with conn.getresponse() as response:
                    body = response.read(MAX_BODY + 1)
                    if response.status != 200:
                        counts["wrong_status"] += 1
                    elif body != expected:
                        counts["wrong_body"] += 1
                    else:
                        latencies.append(time.perf_counter_ns() - began)
                if len(body) > MAX_BODY:
                    conn.close()
            except TimeoutError:
                counts["timeout"] += 1
                conn.close()
            except (OSError, http.client.HTTPException):
                counts[stage] += 1
                conn.close()
        return counts, latencies, time.process_time() - cpu_start, time.monotonic()
    finally:
        conn.close()


def proc_sample(pid):
    base = Path("/proc") / str(pid)
    stat = (base / "stat").read_text().rsplit(")", 1)[1].split()
    status = dict(line.split(":", 1) for line in (base / "status").read_text().splitlines())
    return {"ticks": int(stat[11]) + int(stat[12]),
            "rss_kib": int(status["VmRSS"].split()[0]),
            "hwm_kib": int(status["VmHWM"].split()[0]),
            "threads": int(status["Threads"]),
            "affinity": status["Cpus_allowed_list"].strip()}


def thread_masks(pid):
    masks = Counter()
    for task in (Path("/proc") / str(pid) / "task").iterdir():
        try:
            masks[",".join(map(str, sorted(os.sched_getaffinity(int(task.name)))))] += 1
        except ProcessLookupError:
            continue  # Short-lived sync connection thread; sampled peak is separate.
    return dict(masks)


def summarize_load(results, first, samples, seconds):
    counts = Counter()
    latencies = []
    client_cpu = 0.0
    for counters, observations, cpu, _ in results:
        counts.update(counters)
        latencies.extend(observations)
        client_cpu += cpu
    latencies.sort()
    success = len(latencies)
    errors = sum(counts[key] for key in ERRORS)
    if counts["attempts"] != success + errors:
        raise ValueError("inconsistent HTTP attempt accounting")
    quantiles = {}
    for percentile in (50, 95, 99):
        index = (success * percentile + 99) // 100
        quantiles[f"p{percentile}_ms"] = latencies[index - 1] / 1e6 if success else None
    return dict(
        {name: counts[name] for name in (*ERRORS, "attempts", "connections_opened",
                                        "connection_reuses")},
        **quantiles, success=success, errors=errors,
        elapsed_seconds=seconds, successful_rps=success / seconds,
        server_cpu_percent=(samples[-1]["ticks"] - first["ticks"]) * 100
                           / os.sysconf("SC_CLK_TCK") / seconds,
        client_cpu_percent=client_cpu * 100 / seconds,
        rss_peak_sampled_kib=max(sample["rss_kib"] for sample in samples),
        hwm_kib=max(sample["hwm_kib"] for sample in samples),
        threads_peak_sampled=max(sample["threads"] for sample in samples),
        server_affinity=first["affinity"],
    )


def phase(pool, proc, port, expected, connections, seconds, row):
    first = proc_sample(proc.pid)
    start = time.monotonic() + 0.12
    deadline = start + seconds
    jobs = [pool.apply_async(load_connection, (port, expected, start, deadline))
            for _ in range(connections)]
    samples = [first]
    masks = {}
    try:
        while True:
            if proc.poll() is not None:
                raise LoadAborted("Lab 13 exited during load")
            remaining = deadline - time.monotonic()
            samples.append(proc_sample(proc.pid))
            if remaining <= 0.25 and not masks:
                masks = thread_masks(proc.pid)
            if all(job.ready() for job in jobs):
                break
            if remaining < -TIMEOUT - 4:
                raise LoadAborted("HTTP client workers did not finish in time")
            time.sleep(0.1)
        results = [job.get(timeout=1) for job in jobs]
    except (OSError, KeyError, multiprocessing.TimeoutError) as exc:
        raise LoadAborted(f"load interrupted: {exc}") from exc
    elapsed = max(result[3] for result in results) - start
    row.update(summarize_load(results, first, samples, elapsed), thread_affinity_masks=masks)
    if row["errors"] or any(not observations or not counters["connection_reuses"]
                           for counters, observations, _, _ in results):
        raise RuntimeError("every connection requires successful responses, keep-alive and zero errors")


def run_case(pool, case, stage, repeat, durations, connections, report, builds, binaries, rows, say):
    name = f"{len(rows) + 1:02d}-{case.lab}-{stage}-{case.allocator}-{case.transport}-{case.workers}-{case.option}"
    directory = report / name
    directory.mkdir()
    row = dict(asdict(case), stage=stage, repeat=repeat, case_id=name, connections=connections,
               warmup_target_s=durations[0], measure_target_s=durations[1],
               binary_sha256=builds[case.allocator]["sha256"], endpoint=ASSET_PATH,
               keepalive="HTTP/1.1, one in-flight request per connection")
    rows.append(row)
    say(f"Running {name}", 34)
    try:
        binary = binaries[case.allocator]
        if digest(binary) != row["binary_sha256"]:
            raise ValueError("release binary changed after build")
        used_ports = {previous["port"] for previous in rows if "port" in previous}
        with serve(binary, case, directory, row, used_ports) as (proc, port):
            before = probe(port)
            row["preflight_bodies"] = {path: body.decode() for path, body in before.items()}
            row["warmup"] = {}
            try:
                phase(pool, proc, port, before[ASSET_PATH], connections, durations[0], row["warmup"])
                phase(pool, proc, port, before[ASSET_PATH], connections, durations[1], row)
            except LoadAborted:
                row["postflight_match"] = None
                raise
            except RuntimeError:
                try:
                    row["postflight_match"] = probe(port) == before
                except (OSError, ValueError, http.client.HTTPException):
                    row["postflight_match"] = False
                raise
            if probe(port) != before:
                raise ValueError("post-load fixture changed")
            row["postflight_match"] = True
        row["status"] = "PASS"
        say(f"PASS {name} {row['successful_rps']:,.0f} successful req/s", 32)
    except (OSError, RuntimeError, ValueError, http.client.HTTPException) as exc:
        row.update(status="FAIL", failure=str(exc))
        say(f"FAIL {name}: {exc}", 31)
        if isinstance(exc, LoadAborted):
            raise
    finally:
        write_json(directory / "result.json", row)
    return row


def confirmation_cases(cases, rows):
    """Screening selects paired candidates. It cannot establish a stable ranking."""
    successful = {Case(**{name: row[name] for name in Case.__dataclass_fields__}): row["successful_rps"]
                  for row in rows if row["stage"] == "screen" and row["status"] == "PASS"}
    for lab in dict.fromkeys(case.lab for case in cases):
        for allocator in ALLOCATORS:
            matching = [case for case in cases if case.lab == lab and case.allocator == allocator]
            fixed_workers = min(2 if lab == "15" else 4, max(case.workers for case in matching))
            baseline = Case(lab, allocator, "sync" if lab == "15" else "async", fixed_workers)
            candidates = [case for case in matching if case != baseline and case in successful]
            if baseline in successful and candidates:
                yield baseline, max(candidates, key=successful.__getitem__)


CSV_FIELDS = ("status", "case_id", "lab", "stage", "repeat", "allocator", "transport", "workers",
              "option", "connections", "warmup_target_s", "measure_target_s", "elapsed_seconds",
              "attempts", "success", "errors", *ERRORS, "successful_rps", "p50_ms", "p95_ms", "p99_ms",
              "server_cpu_percent", "client_cpu_percent", "rss_peak_sampled_kib", "hwm_kib",
              "threads_peak_sampled", "server_affinity", "connections_opened", "connection_reuses",
              "postflight_match", "server_exit_code", "binary_sha256", "failure")


def save_report(report, manifest):
    write_json(report / "results.json", manifest)
    with (report / "results.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=CSV_FIELDS, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(manifest["runs"])


def qualify(args, report, say):
    env = os.environ.copy()
    upstream = Path(env["MORMOT_DIR"]).resolve(strict=True)
    revision = capture("git", "rev-parse", "HEAD", cwd=upstream)
    upstream_status = ("git", "status", "--porcelain", "--untracked-files=no")
    if capture(*upstream_status, cwd=upstream):
        raise ValueError("tracked upstream tree has local changes")
    if env.get("LAB_MORMOT_SHA") and env["LAB_MORMOT_SHA"] != revision:
        raise ValueError("upstream revision does not match LAB_MORMOT_SHA")
    if env.get("LAB_SQLITE_MODE", "dynamic") != "dynamic":
        raise ValueError("HTTP-BASE-01 release qualification requires LAB_SQLITE_MODE=dynamic")
    env.update(MORMOT_DIR=str(upstream), LAB_MORMOT_SHA=revision)
    compiler = shutil.which(env.get("FPC_BIN", "fpc"))
    if compiler is None or capture(compiler, "-iV") != "3.2.5":
        raise ValueError("FPC 3.2.5 required through FPC_BIN")
    env["FPC_BIN"] = str(Path(compiler).absolute())
    cpus = sorted(os.sched_getaffinity(0))
    workers = tuple(count for count in (1, 2, 4, 8) if count <= len(cpus))
    cases = list(screens(args.lab, workers))
    rows = []
    builds = {}
    manifest = dict(lab_revision=capture("git", "rev-parse", "HEAD"),
                    lab_status=capture("git", "status", "--porcelain"),
                    source_sha256={str(path.relative_to(ROOT)): digest(path) for path in
                                   (Path(__file__).resolve(), ROOT / "scripts" / "build-labs.sh",
                                    *sorted((ROOT / "labs" / LAB).glob("*.pas")))},
                    mormot_revision=revision, mormot_remote=capture("git", "remote", "get-url", "origin", cwd=upstream),
                    compiler=compiler, compiler_sha256=digest(Path(compiler)), fpc="3.2.5",
                    driver=f"Python {sys.version.split()[0]} http.client (one process per connection)",
                    workload="closed-loop; exact asset body and status for every reply",
                    sqlite="dynamic policy; HTTP fixture does not use SQLite",
                    os=os.uname().release, architecture=os.uname().machine, cpu_affinity=cpus,
                    mode=args.lab, profile=args.profile, connections=args.connections,
                    command=sys.argv, builds=builds, runs=rows, status="INCOMPLETE")
    say(f"Evidence {report}", 34)
    try:
        with (EVIDENCE / "parallel-build.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with tempfile.TemporaryDirectory(prefix="http-release-", dir=report) as folder:
                binaries = {}
                for allocator in ALLOCATORS:
                    binaries[allocator], builds[allocator] = build_release(
                        allocator, Path(folder), report, env, say)
                    save_report(report, manifest)
                with multiprocessing.get_context("spawn").Pool(args.connections) as pool:
                    stage = "smoke" if args.profile == "smoke" else "screen"
                    durations = (1, 1) if stage == "smoke" else (5, 10)
                    for case in cases:
                        run_case(pool, case, stage, 1, durations, args.connections,
                                 report, builds, binaries, rows, say)
                        save_report(report, manifest)
                    if args.profile == "full":
                        for pair in confirmation_cases(cases, rows):
                            for repeat in range(1, 4):
                                for case in (pair if repeat % 2 else tuple(reversed(pair))):
                                    run_case(pool, case, "confirm", repeat, (5, 20), args.connections,
                                             report, builds, binaries, rows, say)
                                    save_report(report, manifest)
                if capture("git", "rev-parse", "HEAD", cwd=upstream) != revision or capture(*upstream_status, cwd=upstream):
                    raise ValueError("upstream changed during qualification")
        expected = len(cases)
        if args.profile == "full":
            expected += 6 * len({(case.lab, case.allocator) for case in cases})
        ok = len(rows) == expected and all(row["status"] == "PASS" for row in rows)
        manifest["status"] = "PASS" if ok else "FAIL"
        say(f"{manifest['status']} {sum(row['status'] == 'PASS' for row in rows)}/{expected} runs",
            32 if ok else 31)
        return 0 if ok else 1
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        manifest.update(status="FAIL", failure=str(exc))
        raise
    except KeyboardInterrupt:
        manifest["status"] = "INTERRUPTED"
        say("FAIL interrupted qualification", 31)
        return 130
    finally:
        save_report(report, manifest)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lab", choices=("15", "16", "both"), default="both")
    parser.add_argument("--profile", choices=("smoke", "full"), default="smoke")
    parser.add_argument("--connections", type=int, choices=range(2, 33), default=16,
                        metavar="2..32")
    parser.add_argument("--color", choices=("auto", "always", "never"), default="auto")
    parser.add_argument("--evidence-parent", type=Path, default=EVIDENCE)
    args = parser.parse_args(argv)
    color = args.color == "always" or (args.color == "auto" and sys.stdout.isatty()
                                       and "NO_COLOR" not in os.environ)

    def say(message, code):
        print(f"\033[{code}m{message}\033[0m" if color else message, flush=True)

    try:
        parent = args.evidence_parent.resolve()
        if not parent.is_relative_to(EVIDENCE.resolve()):
            parser.error("--evidence-parent must be within build/evidence")
        parent.mkdir(parents=True, exist_ok=True)
        prefix = f"HTTP-BASE-01-{args.profile}-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}-"
        report = Path(tempfile.mkdtemp(prefix=prefix, dir=parent))
        try:
            return qualify(args, report, say)
        except (KeyError, OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
            (report / "failure.txt").write_text(str(exc) + "\n")
            say(f"FAIL {exc}", 31)
            return 1
    except OSError as exc:
        say(f"FAIL {exc}", 31)
        return 1


if __name__ == "__main__":
    def handle_sigterm(number, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, handle_sigterm)
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
