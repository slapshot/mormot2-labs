#!/usr/bin/env python3
"""Campagna sintetica release: nessun DB esterno, output univoco in build."""
import argparse
import hashlib
import json
import os
import platform
import shutil
import sqlite3
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "labs/tests"))
from test_lab23f_backup import MODES, RELEASE, backup_case, crash_case


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sizes", nargs="+", type=int, default=[10000, 100000, 1000000])
    parser.add_argument("--repetitions", type=int, default=5)
    parser.add_argument("--output", default="lab23f-results")
    args = parser.parse_args()
    if not all(1024 <= n <= 5000000 for n in args.sizes) or not 1 <= args.repetitions <= 20:
        parser.error("Invalid size/repetitions")
    if Path(args.output).name != args.output or args.output in (".", "..", ""):
        parser.error("Output must be a new directory name in build/")
    out = ROOT / "build" / args.output
    out.mkdir(parents=True, exist_ok=False)
    with (out / "build.log").open("w") as log:
        subprocess.run(["bash", str(ROOT / "scripts/build-labs.sh"), "23f-backup-recovery"],
                       cwd=ROOT, env={**os.environ, "LAB_BUILD_PROFILE": "benchmark"},
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    mormot = Path(os.environ["MORMOT_DIR"])
    static = mormot / "static/x86_64-linux/sqlite3.o"
    provenance = dict(platform=platform.platform(), python_sqlite=sqlite3.sqlite_version,
                      cpu_count=os.cpu_count(),
                      repo=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                      mormot=subprocess.check_output(["git", "-C", str(mormot), "rev-parse", "HEAD"], text=True).strip(),
                      static_sha256=hashlib.sha256(static.read_bytes()).hexdigest(),
                      binary_sha256=hashlib.sha256(RELEASE.read_bytes()).hexdigest(),
                      profile="-O2 RTL", wal_reset_gate="OPEN",
                      sizes=args.sizes, repetitions=args.repetitions)
    (out / "provenance.json").write_text(json.dumps(provenance, indent=2))
    rows = []
    modes = (*MODES, "crash-committed", "crash-uncommitted")
    with (out / "results.jsonl").open("w") as raw:
        for n in args.sizes:
            for rep in range(args.repetitions):
                # Ordine ruotato; ogni run usa nuova fixture. Cache OS non controllata.
                for mode in modes[rep % len(modes):] + modes[:rep % len(modes)]:
                    case = out / f"n{n}-r{rep+1}-{mode}"
                    case.mkdir()
                    if mode.startswith("crash-"):
                        result = crash_case(RELEASE, case, mode.endswith("uncommitted"), n)
                    else:
                        result = backup_case(RELEASE, case, mode, n)
                    result["repetition"] = rep + 1
                    rows.append(result)
                    raw.write(json.dumps(result) + "\n")
                    raw.flush()
                    print(json.dumps(result), flush=True)
                    # Solo file creati in questa directory nuova. Conservare
                    # log e misure; fixture verificata eliminata per spazio.
                    for f in case.rglob("*"):
                        if f.is_file() and (f.name.startswith("source.db") or
                                           f.name.startswith("backup.db")) and f.suffix != ".log":
                            f.unlink()
    summary = []
    for n in sorted(set(args.sizes)):
        for mode in modes:
            group = [r for r in rows if r["rows"] == n and r["mode"] == mode]
            timing = {}
            for key in ("backup_us", "restore_copy_us", "restore_open_us", "decompress_us", "recover_us"):
                values = [r[key] for r in group if r.get(key) is not None]
                if values:
                    timing[key] = dict(median=statistics.median(values), min=min(values), max=max(values))
            summary.append(dict(rows=n, mode=mode, samples=len(group), timings=timing))
    (out / "summary.json").write_text(json.dumps(summary, indent=2))
    print(f"PASS: {len(rows)} validated scenarios; {out}")


if __name__ == "__main__":
    main()
