#!/usr/bin/env python3
"""Lab 23A: matrice scritture SQLite, prove isolate, evidenze verificabili."""
import argparse
import csv
from contextlib import closing
import hashlib
import json
import os
import platform
import random
import signal
import sqlite3
import statistics
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "labs/tests"))
from test_lab23_sqlite_orm import MODES, verify_db

BIN = ROOT / "build/benchmarks/23-sqlite-orm/23-sqlite-orm"


def command(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def run_child(args, log, path, timeout):
    # wait4 restituisce CPU e max RSS del singolo figlio Linux, non del runner.
    # Il campionamento WAL puo' perdere picchi brevi; non e' un limite superiore.
    start = time.monotonic()
    wal_max = 0
    with log.open("wb") as stream:
        child = subprocess.Popen(args, stdout=stream, stderr=subprocess.STDOUT)
        try:
            while True:
                try:
                    wal_max = max(wal_max, Path(str(path) + "-wal").stat().st_size)
                except FileNotFoundError:
                    pass
                pid, status, usage = os.wait4(child.pid, os.WNOHANG)
                if pid:
                    child.returncode = os.waitstatus_to_exitcode(status)
                    break
                if time.monotonic() - start > timeout:
                    raise TimeoutError("SQLite benchmark timed out")
                time.sleep(0.01)
        finally:
            if child.returncode is None:
                try:
                    os.kill(child.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                _, status, _ = os.wait4(child.pid, 0)
                child.returncode = os.waitstatus_to_exitcode(status)
    if child.returncode:
        raise RuntimeError(f"exit {child.returncode}: {log}")
    return {"cpu_user_s": usage.ru_utime, "cpu_system_s": usage.ru_stime,
            "rss_peak_kib": usage.ru_maxrss, "wal_sampled_max_bytes": wal_max,
            "process_elapsed_s": time.monotonic() - start}


def parse(log, mode, rows, chunk, sync):
    lines = log.read_text(encoding="utf-8").splitlines()
    results = [line for line in lines if line.startswith("RESULT ")]
    if len(results) != 1:
        raise ValueError("Expected one RESULT line")
    values = dict(field.split("=", 1) for field in results[0].split()[1:])
    if values.pop("mode") != mode:
        raise ValueError("Unexpected result mode")
    result = {key: int(value) for key, value in values.items()}
    if result["rows"] != rows or result["chunks"] != (rows + chunk - 1) // chunk:
        raise ValueError("Unexpected rows/chunks")
    if not (0 <= result["commit_max_us"] <= result["commit_us"] <= result["elapsed_us"]
            and result["elapsed_us"] > 0):
        raise ValueError("Invalid timings")
    settings = dict(line.split(" ", 1) for line in lines if line.startswith((
        "SQLITE_VERSION ", "SQLITE_SOURCE_ID ", "SYNCHRONOUS ", "PAGE_SIZE ",
        "CACHE_SIZE ", "WAL_AUTOCHECKPOINT ", "JOURNAL_MODE ", "LOCKING_MODE ")))
    if (settings["SYNCHRONOUS"] != str({"full": 2, "normal": 1, "off": 0}[sync])
            or settings["JOURNAL_MODE"] != "wal" or settings["LOCKING_MODE"] != "normal"
            or settings["WAL_AUTOCHECKPOINT"] != "1000"):
        raise ValueError("Unexpected SQLite settings")
    result.update({k.lower(): v for k, v in settings.items()})
    options = sorted(line.removeprefix("COMPILE_OPTION ") for line in lines if line.startswith("COMPILE_OPTION "))
    if not options:
        raise ValueError("Missing SQLite compile options")
    result["sqlite_compile_options"] = "|".join(options)
    result["rows_per_s"] = rows * 1_000_000 / result["elapsed_us"]
    # orm-auto: il commit implicito e' incluso in elapsed, non isolabile.
    result["commit_mean_us"] = (result["commit_us"] / result["chunks"]
                                 if mode != "orm-auto" else None)
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--rows", type=int, default=10000)
    p.add_argument("--chunks", type=int, nargs="+", default=[1, 100, 1000, 10000])
    p.add_argument("--repetitions", type=int, default=5)
    p.add_argument("--sync", choices=["full", "normal", "off"], nargs="+", default=["full"])
    p.add_argument("--timeout", type=float, default=300)
    p.add_argument("--seed", type=int, default=23)
    p.add_argument("--keep-db", action="store_true", help="Conserva fixture SQLite sintetiche")
    args = p.parse_args()
    if not (2 <= args.rows <= 100000 and 1 <= args.repetitions <= 20
            and 0 < args.timeout <= 3600
            and all(1 <= n <= min(args.rows, 10000) for n in args.chunks)):
        p.error("invalid rows/chunks/repetitions/timeout")
    if len(set(args.chunks)) != len(args.chunks) or len(set(args.sync)) != len(args.sync):
        p.error("duplicate chunks or sync modes")
    out = ROOT / "build/lab23-results" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True, exist_ok=False)
    print("RESULT_DIR", out, flush=True)
    if command("git", "status", "--porcelain", "--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean before benchmark")
    env = dict(os.environ, LAB_BUILD_PROFILE="benchmark", LAB_MEMORY_MANAGER="rtl",
               LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC", None)
    with (out / "build.log").open("wb") as log:
        subprocess.run(["bash", "scripts/build-labs.sh", "23-sqlite-orm"], cwd=ROOT,
                       env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
    fpc = os.environ.get("FPC_BIN", "fpc")
    mormot = Path(os.environ["MORMOT_DIR"])
    meta = {"args": vars(args), "git": command("git", "rev-parse", "HEAD"),
            "tracked_checkout_clean": True,
            "mormot": command("git", "-C", str(mormot), "rev-parse", "HEAD"),
            "fpc": command(fpc, "-iV"), "binary_sha256": hashlib.sha256(BIN.read_bytes()).hexdigest(),
            "static_sqlite_sha256": hashlib.sha256((mormot / "static/x86_64-linux/sqlite3.o").read_bytes()).hexdigest(),
            "platform": platform.platform(), "cpu_count": os.cpu_count(),
            "cpu_affinity": sorted(os.sched_getaffinity(0)), "load": os.getloadavg(),
            "cpuinfo_model": next((line.split(":", 1)[1].strip()
                                  for line in Path("/proc/cpuinfo").read_text().splitlines()
                                  if line.startswith("model name")), "unknown"),
            "python_sqlite": sqlite3.sqlite_version, "profile": "-O2 RTL",
            "filesystem_device": out.stat().st_dev}
    try:
        meta["filesystem"] = command("findmnt", "-T", str(out), "-no", "FSTYPE")
    except (OSError, subprocess.CalledProcessError):
        meta["filesystem"] = "unknown"
    write_json(out / "metadata.json", meta)
    cases = [(sync, mode, chunk) for sync in args.sync for chunk in args.chunks
             for mode in MODES if mode != "orm-auto" or chunk == 1]
    rng = random.Random(args.seed)
    records = []
    errors = []
    # Un warm-up non misurato per modalita'/durabilita', DB distinto.
    def one(sync, mode, chunk, repetition, count, warmup=False):
        case = out / (("warmup-" if warmup else "") + f"{sync}-{mode}-c{chunk}-r{repetition}")
        case.mkdir()
        path, log = case / "fixture.sqlite", case / "run.log"
        usage = run_child([str(BIN), mode, str(path), str(count), str(chunk), sync],
                          log, path, args.timeout)
        result = parse(log, mode, count, chunk, sync)
        verify_db(path, count)
        with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as db:
            schema = db.execute("SELECT type,name,sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type,name").fetchall()
        result.update(usage)
        result.update({"sync": sync, "mode": mode, "chunk": chunk, "repetition": repetition,
                       "db_bytes_after_close": path.stat().st_size, "verified": True,
                       "schema_sha256": hashlib.sha256(json.dumps(schema).encode()).hexdigest()})
        write_json(case / "result.json", result)
        if not args.keep_db:
            path.unlink()
            # Non cancellare manualmente journal: il writer/reader deve averli chiusi.
        return result

    try:
        for sync in args.sync:
            for mode in MODES:
                if mode == "orm-auto" and 1 not in args.chunks:
                    continue
                count = min(args.rows, 131)
                chunk = 1 if mode == "orm-auto" else min(count, max(args.chunks))
                one(sync, mode, chunk, 0, count, True)
        for repetition in range(1, args.repetitions + 1):
            order = cases[:]
            rng.shuffle(order)
            for sync, mode, chunk in order:
                result = one(sync, mode, chunk, repetition, args.rows)
                if records:
                    for k in ("schema_sha256", "sqlite_version", "sqlite_source_id",
                              "page_size", "cache_size", "wal_autocheckpoint", "sqlite_compile_options"):
                        if result[k] != records[0][k]:
                            raise ValueError(f"Configuration drift: {k}")
                records.append(result)
                with (out / "runs.jsonl").open("a", encoding="utf-8") as stream:
                    stream.write(json.dumps(result) + "\n")
                print(f"{sync:6} {mode:12} chunk={chunk:5} rep={repetition}: "
                      f"{result['rows_per_s']:12.0f} rows/s  VERIFIED", flush=True)
    except Exception as exc:
        errors.append(str(exc))
        raise
    finally:
        write_json(out / "failures.json", errors)
        if records:
            with (out / "runs.csv").open("w", newline="", encoding="utf-8") as stream:
                writer = csv.DictWriter(stream, fieldnames=list(records[0]))
                writer.writeheader()
                writer.writerows(records)
        summary = []
        for sync, mode, chunk in cases:
            group = [r for r in records if (r["sync"], r["mode"], r["chunk"]) == (sync, mode, chunk)]
            if not group:
                continue
            rates = [r["rows_per_s"] for r in group]
            summary.append({"sync": sync, "mode": mode, "chunk": chunk, "n": len(group),
                            "rows_per_s_median": statistics.median(rates),
                            "rows_per_s_min": min(rates), "rows_per_s_max": max(rates),
                            "cpu_s_median": statistics.median(r["cpu_user_s"]+r["cpu_system_s"] for r in group),
                            "rss_peak_kib_max": max(r["rss_peak_kib"] for r in group),
                            "commit_mean_us_median": None if mode == "orm-auto" else
                                statistics.median(r["commit_mean_us"] for r in group),
                            "commit_max_us": None if mode == "orm-auto" else max(r["commit_max_us"] for r in group)})
        write_json(out / "summary.json", summary)
    if len(records) != len(cases) * args.repetitions:
        raise RuntimeError("Incomplete benchmark")
    print(f"PASS {len(records)}/{len(records)} verified runs: {out}", flush=True)


if __name__ == "__main__":
    main()
