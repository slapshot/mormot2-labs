#!/usr/bin/env python3
"""MM-REQUAL-01: isolated Lab 24 builds, native regressions and process oracles."""

import argparse
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import selectors
import shlex
import shutil
import signal
import statistics
import subprocess
import sys
import tarfile
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "build" / "evidence"
LAB = "24-memory-allocators"
PROFILES = ("rtl", "server", "boost", "libc")
WARNING = "WARNING! THIS PROGRAM LEAKS MEMORY!"
MAP_LINE = re.compile(r"\s*(0x[0-9a-fA-F]+)\s+(\S+)$")
MAP_CODE = re.compile(r"\s*(0x[0-9a-fA-F]+)\s+(0x[0-9a-fA-F]+)\s+.+\.o$")


def capture(*command):
    return subprocess.check_output(command, cwd=ROOT, text=True, timeout=15).strip()


def git(directory, *args):
    return capture("git", "-C", str(directory), *args)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def save(path, data):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(data, indent=2, allow_nan=False) + "\n")
    temporary.replace(path)


def tree_patch(path):
    with path.open("wb") as stream:
        subprocess.run(["git", "diff", "HEAD", "--binary"], cwd=ROOT, stdout=stream, check=True)
        for name in git(ROOT, "ls-files", "--others", "--exclude-standard", "-z").split("\0"):
            if name:
                result = subprocess.run(["git", "diff", "--no-index", "--binary", "--",
                                         "/dev/null", name], cwd=ROOT, stdout=stream)
                if result.returncode != 1:
                    raise RuntimeError(f"diff failed for {name}: {result.returncode}")


def archive(report):
    target = report.with_suffix(".tar.xz")
    temporary = report.with_suffix(".tar.xz.tmp")
    with tarfile.open(temporary, "w:xz") as bundle:
        bundle.add(report, arcname=report.name)
    temporary.replace(target)
    sidecar = target.with_suffix(".xz.sha256")
    temporary = sidecar.with_suffix(".sha256.tmp")
    temporary.write_text(f"{digest(target)}  {target.name}\n")
    temporary.replace(sidecar)
    return target, sidecar


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def field(log, key):
    values = re.findall(rf"^{re.escape(key)} (.*)$", log, re.MULTILINE)
    require(len(values) == 1, f"expected one {key} record, got {len(values)}")
    return values[0]


def stop(process):
    if process.poll() is None:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=5)


def run_command(command, directory, log_name, timeout, env=None, expected=0):
    log = directory / log_name
    started = time.monotonic()
    with log.open("wb") as stream:
        stream.write((shlex.join(map(str, command)) + "\n").encode())
        stream.flush()
        with subprocess.Popen(command, cwd=directory, env=env, start_new_session=True,
                              stdin=subprocess.DEVNULL, stdout=stream,
                              stderr=subprocess.STDOUT) as process:
            try:
                status = process.wait(timeout=timeout)
            finally:
                stop(process)
    require(status == expected, f"{log}: exit {status}, expected {expected}")
    return log.read_text(errors="replace"), time.monotonic() - started


def verify_upstream(directory, revision):
    require(git(directory, "rev-parse", "HEAD") == revision, "mORMot2 revision changed")
    require(not git(directory, "status", "--porcelain"), "mORMot2 checkout is dirty")


def provenance(env):
    upstream = Path(env["MORMOT_DIR"]).resolve(strict=True)
    compiler = shutil.which(env.get("FPC_BIN", "fpc"))
    require(compiler, "FPC unavailable")
    compiler = Path(compiler).resolve(strict=True)
    require(capture(str(compiler), "-iV") == "3.2.5", "FPC 3.2.5 required")
    require(platform.system() == "Linux" and platform.machine() == "x86_64", "Linux x86_64 required")
    origin = git(upstream, "remote", "get-url", "origin")
    require(origin.rstrip("/").removesuffix(".git").lower() in
            {"https://github.com/synopse/mormot2", "git@github.com:synopse/mormot2",
             "ssh://git@github.com/synopse/mormot2"}, "official mORMot2 checkout required")
    revision = git(upstream, "rev-parse", "HEAD")
    verify_upstream(upstream, revision)
    require(not env.get("LAB_MORMOT_SHA") or env["LAB_MORMOT_SHA"] == revision,
            "LAB_MORMOT_SHA does not match the clean checkout")
    env.update(MORMOT_DIR=str(upstream), FPC_BIN=str(compiler), LAB_MORMOT_SHA=revision,
               LC_ALL="C")
    env.setdefault("LAB_SQLITE_MODE", "dynamic")
    # HeapTrc is enabled explicitly only for the debug suite.
    env.pop("HEAPTRC", None)
    backend = Path(capture(str(compiler), "-PB")).resolve(strict=True)
    sources = {}
    for name in ("src/mormot.uses.inc", "src/core/mormot.core.fpcx64mm.pas",
                 "src/core/mormot.core.fpclibcmm.pas"):
        sources[name] = digest(upstream / name)
    return {
        "lab_revision": git(ROOT, "rev-parse", "HEAD"),
        "lab_status": git(ROOT, "status", "--porcelain"),
        "mormot_dir": str(upstream), "mormot_origin": origin, "mormot_revision": revision,
        "allocator_source_sha256": sources,
        "fpc": capture(str(compiler), "-i"), "compiler": str(compiler),
        "compiler_sha256": digest(compiler), "backend": str(backend), "backend_sha256": digest(backend),
        "linker": capture("ld", "--version").splitlines()[0],
        "libc": capture("getconf", "GNU_LIBC_VERSION"),
        "allocator_environment": {key: value for key, value in env.items()
                                  if key in ("GLIBC_TUNABLES", "LD_PRELOAD", "LD_LIBRARY_PATH")
                                  or key.startswith("MALLOC_")},
        "kernel": platform.platform(), "os": Path("/etc/os-release").read_text(),
        "cpu": capture("lscpu"), "affinity": sorted(os.sched_getaffinity(0)),
        "sqlite_mode": env["LAB_SQLITE_MODE"], "build_jobs": 1,
    }


def link_symbols(path, profile):
    symbols = {}
    section = None
    for line in path.read_text(errors="replace").splitlines():
        # GNU ld omits public labels for LIBC's local wrappers. Its linked
        # function sections still report their start address and code size.
        if line.startswith(" .text.n_"):
            section = line.strip().removeprefix(".text.n_").upper()
            continue
        code = MAP_CODE.fullmatch(line)
        if section and code and int(code[1], 16) and int(code[2], 16):
            symbols[section] = int(code[1], 16)
        section = None
        match = MAP_LINE.fullmatch(line)
        if not match:
            continue
        address, symbol = match.groups()
        if int(address, 16):
            symbols[symbol.upper()] = int(address, 16)

    prefixes = {
        "rtl": ("SYSTEM_$$_SYSGETMEM$", "SYSTEM_$$_SYSFREEMEM$", None),
        "server": ("MORMOT.CORE.FPCX64MM_$$__GETMEM$", "MORMOT.CORE.FPCX64MM_$$__FREEMEM$",
                   "MORMOT.CORE.FPCX64MM_$$_INIT$"),
        "libc": ("MORMOT.CORE.FPCLIBCMM_$$__GETMEM$", "MORMOT.CORE.FPCLIBCMM_$$__FREEMEM$",
                 "MORMOT.CORE.FPCLIBCMM_$$_INIT$"),
    }
    active = "server" if profile in ("server", "boost", "server-leaks") else profile
    if profile != "debug":
        for candidate in ("server", "libc"):
            require(any(s.startswith(prefixes[candidate][2]) for s in symbols)
                    == (candidate == active), f"{profile}: allocator initializer mismatch")
        require(not any("HEAPTRC_" in s for s in symbols), f"{profile}: HeapTrc linked")
    else:
        require(any("HEAPTRC_" in s for s in symbols), "debug: missing HeapTrc")
        active = "rtl"
    result = {}
    for key, prefix in zip(("getmem", "freemem", "init"), prefixes[active]):
        if prefix is not None:
            matches = {symbol: address for symbol, address in symbols.items()
                       if symbol.startswith(prefix)}
            require(len(set(matches.values())) == 1, f"{profile}: expected one link address for {prefix}")
            result[key] = matches
    return result


def build(profile, report, env, revision):
    verify_upstream(env["MORMOT_DIR"], revision)
    debug = profile == "debug"
    base = ROOT / "build" / ("labs" if debug else "benchmarks")
    if profile not in ("debug", "rtl"):
        base = base / "mm" / profile
    binary = base / LAB / LAB
    link = binary.with_suffix(".map")
    link.unlink(missing_ok=True)
    binary.unlink(missing_ok=True)
    build_env = dict(env, LAB_BUILD_PROFILE="debug" if debug else "benchmark",
                     LAB_MEMORY_MANAGER="rtl" if debug else profile)
    _, seconds = run_command(["bash", ROOT / "scripts" / "build-labs.sh", LAB],
                             report, f"build-{profile}.log", 180, build_env)
    map_copy = report / f"{profile}.map"
    shutil.copyfile(link, map_copy)
    header = capture("readelf", "-h", str(binary))
    require(re.search(r"Type:\s+EXEC\b", header), "runtime address comparison requires ELF EXEC")
    (report / f"elf-{profile}.txt").write_text(header + "\n")
    return binary, {
        "seconds": seconds, "jobs": 1, "sha256": digest(binary),
        "map_sha256": digest(map_copy), "symbols": link_symbols(map_copy, profile),
        "log": f"build-{profile}.log",
    }


def manager_oracle(log, profile, build_result):
    getmem, freemem = (int(value, 16) for value in field(log, "MANAGER").split())
    for name, address in (("getmem", getmem), ("freemem", freemem)):
        require(address in build_result["symbols"][name].values(),
                f"{profile}: installed {name} address disagrees with map")
    native_flags = None
    if profile in ("server", "boost", "server-leaks"):
        native_flags = field(log, "NATIVE_FLAGS").split()
        expected = "BOOST" if profile == "boost" else "SERVER"
        require(native_flags[0] == expected, f"{profile}: native profile is {native_flags}")
        require({"assumt", "tinpt", "erms", "debug"} <= set(native_flags),
                f"{profile}: expected default SERVER directives")
        require(("smallpool" in native_flags) == (profile == "boost"), "BOOST smallpool mismatch")
        require(("repmemleak" in native_flags) == (profile == "server-leaks"), "leak flag mismatch")
    return {"getmem": hex(getmem), "freemem": hex(freemem), "native_flags": native_flags}


def native_suite(binary, profile, directory, env):
    directory.mkdir()
    heap_log = directory / "heaptrc.log"
    test_env = dict(env, HEAPTRC=f"log={heap_log}") if profile == "debug" else env
    log, seconds = run_command([binary], directory, "native.log", 60, test_env)
    match = re.search(r"^NATIVE_RESULT assertions=([1-9]\d*) failed=0 cases_failed=0\s*$",
                      log, re.MULTILINE)
    require(match and "All tests passed successfully." in log, f"{profile}: invalid native result")
    require(WARNING not in log, f"{profile}: unexpected native leak report")
    if profile == "debug":
        require(re.search(r"^0 unfreed memory blocks", heap_log.read_text(), re.MULTILINE),
                "debug: HeapTrc reported outstanding blocks")
    return {"assertions": int(match[1]), "seconds": seconds, "heaptrc": profile == "debug"}


def diagnostic(binary, report, build_result, env):
    results = {}
    for mode in ("clean", "leak"):
        log, seconds = run_command([binary, "diagnostic", mode], report,
                                   f"diagnostic-{mode}.log", 30, env)
        runtime = manager_oracle(log, "server-leaks", build_result)
        require(field(log, "DIAGNOSTIC") == f"{mode} 37", "missing 37-byte control")
        require((WARNING in log) == (mode == "leak"), f"unexpected diagnostic {mode} outcome")
        if mode == "leak":
            require(re.search(r"Total small block leaks = 1\b", log), "expected one native leak")
        results[mode] = {"seconds": seconds, "runtime": runtime}
    return results


def proc_memory(pid, with_pss):
    base = Path(f"/proc/{pid}")
    status = (base / "status").read_text()
    rss = re.search(r"^VmRSS:\s+(\d+) kB$", status, re.MULTILINE)
    hwm = re.search(r"^VmHWM:\s+(\d+) kB$", status, re.MULTILINE)
    if not rss or not hwm:
        raise ProcessLookupError(pid)
    pss = None
    if with_pss:
        try:
            rollup = (base / "smaps_rollup").read_text()
            match = re.search(r"^Pss:\s+(\d+) kB$", rollup, re.MULTILINE)
            if match:
                pss = int(match[1])
        except OSError:
            pass  # The host may not expose smaps_rollup.
    return {"rss_kib": int(rss[1]), "hwm_kib": int(hwm[1]), "pss_kib": pss}


def measure(binary, mode, n, parameter, directory, env):
    directory.mkdir()
    command = [binary, "measure", mode, str(n), str(parameter)]
    timeout = parameter + 30 if mode == "churn" else 60
    interval = 0.2 if mode == "churn" else 0.005
    pss_interval = 1 if mode == "churn" else 0.02
    samples = []
    started = time.monotonic()
    phase = "START"
    tick = next_pss = started

    def snapshot(tag, with_pss):
        sample = proc_memory(process.pid, with_pss)
        sample.update(tag=tag, seconds=round(time.monotonic() - started, 6))
        samples.append(sample)
        sample_log.write(json.dumps(sample) + "\n")
        return sample

    log_path = directory / "process.log"
    (directory / "command.txt").write_text(shlex.join(map(str, command)) + "\n")
    with log_path.open("wb") as raw, (directory / "procfs.jsonl").open("w") as sample_log, \
         subprocess.Popen(command, cwd=directory, env=env, start_new_session=True,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, bufsize=0) as process, \
         selectors.DefaultSelector() as selector:
        selector.register(process.stdout, selectors.EVENT_READ)
        pending = b""
        try:
            while True:
                now = time.monotonic()
                require(now - started < timeout, f"{directory.name}: external timeout")
                if phase == "BEFORE" and now >= tick:
                    try:
                        snapshot("WORK", now >= next_pss)
                    except (FileNotFoundError, ProcessLookupError):
                        pass
                    tick = now + interval
                    if now >= next_pss:
                        next_pss = now + pss_interval
                ready = selector.select(interval)
                if not ready:
                    continue
                chunk = os.read(process.stdout.fileno(), 65536)
                if not chunk:
                    break
                raw.write(chunk)
                pending += chunk
                while b"\n" in pending:
                    line, pending = pending.split(b"\n", 1)
                    if line not in (b"SYNC BEFORE", b"SYNC AFTER"):
                        continue
                    tag = line.split()[1].decode()
                    require((phase, tag) in (("START", "BEFORE"), ("BEFORE", "AFTER")),
                            f"unexpected measurement checkpoint {phase}/{tag}")
                    phase = tag
                    snapshot(tag, True)
                    if tag == "AFTER" and mode == "churn":
                        time.sleep(1)
                        snapshot("DRAIN_IDLE", True)
                    process.stdin.write(tag.encode() + b"\n")
            require(process.wait(timeout=5) == 0, f"{directory.name}: workload exited {process.returncode}")
            require(phase == "AFTER" and not pending, f"{directory.name}: incomplete measurement")
        finally:
            stop(process)
    return log_path.read_text(errors="replace"), samples, time.monotonic() - started


def case_oracle(log, profile, mode, n, parameter):
    require("PASS Lab 24" in log.splitlines(), "missing final completion")
    require(field(log, "ALLOCATOR") == profile, "allocator label mismatch")
    keys = ("ELAPSED_US", "CHECKSUM", "ALLOCATIONS", "RELEASES", "PEAK_OBJECTS", "LIVE_OBJECTS",
            "TRANSFERS", "DESTROYED", "WRONG_THREAD", "CYCLES", "LIVE_BLOCKS", "LIVE_BYTES",
            "OBJECT_REFERENCE_BYTES")
    result = {key.lower(): int(field(log, key)) for key in keys}
    total = n * (n + 1) // 2
    require(result["elapsed_us"] > 0 and result["object_reference_bytes"] == 8,
            "invalid elapsed time or reference size")
    require(result["live_objects"] == result["live_blocks"] == result["live_bytes"] == 0,
            "live set did not drain")
    checksum, allocations, peak = total, n, 0
    transfers = destroyed = cycles = 0
    if mode == "raw":
        checksum, allocations = 2 * total, n + n // 2
    elif mode == "objects":
        peak = min(n, parameter)
    elif mode == "transfer":
        peak, transfers, destroyed = parameter, n, n
    elif mode == "churn":
        cycles = result["cycles"]
        require(cycles > 1 and result["elapsed_us"] >= parameter * 1000000 - 20000,
                "churn did not run for the requested duration")
        checksum, allocations = total * cycles, n * (cycles + 1)
        active = [tuple(map(int, row.split())) for row in
                  re.findall(r"^ACTIVE (.*)$", log, re.MULTILINE)]
        payload = [sum(16 + ((i * 37 + phase * 97) % 1009) for i in range(1, n + 1))
                   for phase in (0, 1)]
        previous = 0
        for cycle, live, live_bytes, allocated, released, checked in active:
            require(previous < cycle <= cycles and live == n and live_bytes == payload[cycle % 2],
                    "invalid active churn payload or cycle order")
            require(allocated == n * (cycle + 1) and released == n * cycle
                    and checked == total * cycle, "invalid active churn accounting")
            previous = cycle
        require(len(active) >= max(2, parameter // 10) and previous == cycles,
                "insufficient active churn checkpoints")
        result["active_checkpoints"] = len(active)
    expected = {"checksum": checksum, "allocations": allocations, "releases": allocations,
                "peak_objects": peak, "transfers": transfers, "destroyed": destroyed,
                "wrong_thread": 0, "cycles": cycles}
    for key, value in expected.items():
        require(result[key] == value, f"{mode}: {key} expected {value}, got {result[key]}")
    return result


def legacy_cli(binary, report, env):
    # Retain the historical odd-partition, partial-window and CLI rejection cases.
    for mode, parameters in (("raw", (1, 2, 4)), ("objects", (1025, 127, 1))):
        for parameter in parameters:
            directory = report / f"legacy-{mode}-{parameter}"
            directory.mkdir()
            heap_log = directory / "heaptrc.log"
            log, _ = run_command([binary, mode, "1025", str(parameter)], directory,
                                 "process.log", 30, dict(env, HEAPTRC=f"log={heap_log}"))
            case_oracle(log, "rtl", mode, 1025, parameter)
            for key in ("MEMORY_BEFORE", "MEMORY_AFTER"):
                require(len(field(log, key).split()) == 2 and
                        all(int(value) > 0 for value in field(log, key).split()), f"invalid {key}")
            require(re.search(r"^0 unfreed memory blocks", heap_log.read_text(), re.MULTILINE),
                    f"{directory.name}: HeapTrc reported outstanding blocks")
    for mode, parameter in (("objects", 1025), ("raw", 17)):
        run_command([binary, mode, "1024", str(parameter)], report,
                    f"invalid-{mode}.log", 10, env, expected=2)
    return 8


def trial(binary, profile, build_result, report, env, rep, case, mode, n, parameter):
    directory = report / f"r{rep}-{profile}-{case}"
    log, samples, wall = measure(binary, mode, n, parameter, directory, env)
    runtime = manager_oracle(log, profile, build_result)
    result = case_oracle(log, profile, mode, n, parameter)
    before, after = (next(s for s in samples if s["tag"] == tag) for tag in ("BEFORE", "AFTER"))
    pss = [s["pss_kib"] for s in samples if s["pss_kib"] is not None]
    result.update(profile=profile, repetition=rep, case=case, items=n, parameter=parameter,
                  wall_seconds=wall, runtime=runtime, work_samples=sum(s["tag"] == "WORK" for s in samples),
                  rss_before_kib=before["rss_kib"], rss_after_kib=after["rss_kib"],
                  rss_peak_sampled_kib=max(s["rss_kib"] for s in samples),
                  hwm_kib=max(s["hwm_kib"] for s in samples),
                  pss_before_kib=before["pss_kib"], pss_after_kib=after["pss_kib"],
                  pss_peak_sampled_kib=max(pss, default=None))
    if mode == "churn":
        result["drain_idle"] = samples[-1]
    return result


def summary(rows):
    summaries = []
    for profile, case in dict.fromkeys((r["profile"], r["case"]) for r in rows):
        group = [r for r in rows if r["profile"] == profile and r["case"] == case]
        metrics = {}
        for key in ("elapsed_us", "rss_before_kib", "rss_peak_sampled_kib", "rss_after_kib",
                    "hwm_kib", "pss_before_kib", "pss_peak_sampled_kib", "pss_after_kib"):
            values = [r[key] for r in group if r[key] is not None]
            metrics[key] = ({"median": statistics.median(values), "min": min(values), "max": max(values)}
                            if values else None)
        summaries.append(dict(profile=profile, case=case, trials=len(group), metrics=metrics))
    return summaries


def campaign(report, data, env, say):
    data["provenance"] = provenance(env)
    revision = data["provenance"]["mormot_revision"]
    data["gates"]["M1"] = "FAIL"
    save(report / "results.json", data)
    binaries = {}
    for profile in ("debug", *PROFILES, "server-leaks"):
        binary, build_result = build(profile, report, env, revision)
        binaries[profile] = binary
        data["builds"][profile] = build_result
        save(report / "results.json", data)
        say(f"Build {profile} · {build_result['seconds']:.2f} s", 32)

    # Each fresh process binds the actual manager to its link-map addresses.
    for profile in PROFILES:
        log, _, _ = measure(binaries[profile], "raw", 1024, 1, report / f"identity-{profile}", env)
        data["builds"][profile]["runtime"] = manager_oracle(log, profile, data["builds"][profile])
        case_oracle(log, profile, "raw", 1024, 1)
    data["diagnostic"] = diagnostic(binaries["server-leaks"], report, data["builds"]["server-leaks"], env)
    data["gates"]["M1"] = "PASS"
    save(report / "results.json", data)
    say("M1 PASS · build e identità degli allocatori, controlli diagnostici", 32)

    data["gates"]["M2"] = "FAIL"
    for profile, binary in binaries.items():
        result = native_suite(binary, profile, report / f"native-{profile}", env)
        data["native"][profile] = result
        save(report / "results.json", data)
        say(f"Suite {profile} · {result['assertions']} asserzioni", 32)

    data["legacy_cli_checks"] = legacy_cli(binaries["debug"], report, env)

    full = data["mode"] == "full"
    n, window, repetitions = (200000, 4096, 3) if full else (4097, 4096, 1)
    cases = (("raw-1", "raw", 1), ("raw-4", "raw", 4),
             ("retained", "objects", n), ("window", "objects", window))
    rows = data["trials"]

    def execute(rep, profile, case, mode, items, parameter):
        row = trial(binaries[profile], profile, data["builds"][profile], report, env,
                    rep, case, mode, items, parameter)
        rows.append(row)
        save(report / "results.json", data)
        say(f"{profile:6} {case:8} r{rep} · {row['elapsed_us']/1000:10.3f} ms"
            f" · RSS picco campionato {row['rss_peak_sampled_kib']} KiB", 32)

    for rep in range(1, repetitions + 1):
        ordered_profiles = (PROFILES, PROFILES[::-1], PROFILES[1:] + PROFILES[:1])[rep - 1]
        ordered_cases = cases if rep % 2 else cases[::-1]
        for profile in ordered_profiles:
            for case, mode, parameter in ordered_cases:
                execute(rep, profile, case, mode, n, parameter)
    for profile in ("rtl", "server"):
        execute(1, profile, "transfer", "transfer", n, 256)
    for profile in ("server", "rtl"):
        seconds = 600 if full else 2
        say(f"Churn {profile} · {seconds} s")
        execute(1, profile, "churn", "churn", 4096, seconds)
    verify_upstream(env["MORMOT_DIR"], revision)
    data["gates"]["M2"] = "PASS" if full else "SMOKE PASS"
    data["gates"]["M3"] = "EVIDENCE READY" if full else "SMOKE EVIDENCE READY"
    say(f"M2 {data['gates']['M2']} · {4 * len(PROFILES) * repetitions} prove matrice,"
        " 2 transfer, 2 churn", 32)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("smoke", "full"), default="smoke")
    parser.add_argument("--color", choices=("auto", "always", "never"), default="auto")
    args = parser.parse_args()
    color = args.color == "always" or (args.color == "auto" and sys.stdout.isatty()
                                      and "NO_COLOR" not in os.environ)

    def say(message, code=36):
        print(f"\033[{code}m{message}\033[0m" if color else message, flush=True)

    def interrupt(signum, _frame):
        raise InterruptedError(f"signal {signum}")

    EVIDENCE.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    report = Path(tempfile.mkdtemp(prefix=f"MM-REQUAL-01-{args.mode}-{stamp}-", dir=EVIDENCE))
    data = {"mode": args.mode, "started_utc": datetime.now(timezone.utc).isoformat(),
            "gates": dict(M1="NOT RUN", M2="NOT RUN", M3="PENDING"),
            "builds": {}, "native": {}, "trials": []}
    started = time.monotonic()
    say(f"Evidenza · {report}")
    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGINT, interrupt)
    try:
        tree_patch(report / "working-tree.patch")
        env = os.environ.copy()
        with (EVIDENCE / "parallel-build.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            data["gates"]["M1"] = "FAIL"
            campaign(report, data, env, say)
    except Exception as error:
        data["error"] = f"{type(error).__name__}: {error}"
        data["gates"]["M3"] = "FAILURE EVIDENCE READY"
        say(data["error"], 31)
    finally:
        data["wall_seconds"] = time.monotonic() - started
        save(report / "results.json", data)
        save(report / "summary.json", summary(data["trials"]))
        target, sidecar = archive(report)
        say(f"Archivio · {target}")
        say(f"SHA-256 · {sidecar}")
    return int("error" in data)


if __name__ == "__main__":
    sys.exit(main())
