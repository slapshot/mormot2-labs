#!/usr/bin/env python3
"""Campagna seriale Lab30: subprocess freschi, oracle per ogni misura."""
import argparse
import hashlib
import json
import os
import platform
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "labs/tests"))
from test_lab30_data_collections import LAB, RELEASE, MODES, scenario


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--output", default="lab30-results")
    p.add_argument("--repetitions", type=int, default=3)
    p.add_argument("--smoke", action="store_true")
    a = p.parse_args()
    if not 1 <= a.repetitions <= 10:
        p.error("Invalid repetitions")
    relative = Path(a.output)
    if relative.is_absolute() or not relative.parts or ".." in relative.parts:
        p.error("Expected relative directory under build")
    root = (ROOT / "build").resolve()
    out = root / relative
    if out.resolve() == root or not out.resolve().is_relative_to(root):
        p.error("Output outside build")
    out.mkdir(parents=True, exist_ok=False)
    with (out/"build.log").open("w") as log:
        subprocess.run(["bash", str(ROOT/"scripts/build-labs.sh"), LAB],
                       cwd=ROOT, env={**os.environ, "LAB_BUILD_PROFILE": "benchmark",
                       "LAB_MEMORY_MANAGER": "rtl"}, stdout=log,
                       stderr=subprocess.STDOUT, check=True, timeout=900)
    sizes = (1000,) if a.smoke else (1000, 10000, 100000, 1000000)
    mormot = Path(os.environ.get("MORMOT_DIR",
                 ""))
    def cmd(args, cwd=ROOT):
        return subprocess.check_output(args, cwd=cwd, text=True).strip()
    prov = dict(schema_version=1, lab=30, repo=cmd(["git", "rev-parse", "HEAD"]),
                mormot=cmd(["git", "rev-parse", "HEAD"], mormot),
                fpc=cmd([os.environ.get("FPC_BIN", "fpc"), "-iV"]),
                binary_sha256=hashlib.sha256(RELEASE.read_bytes()).hexdigest(),
                platform=platform.platform(), cpu_count=os.cpu_count(),
                profile="-O2 RTL no HeapTrc", sizes=sizes, modes=MODES,
                repetitions=a.repetitions, warmup="none: cold fresh subprocess")
    (out/"provenance.json").write_text(json.dumps(prov, indent=2))
    rows = []
    with (out/"results.jsonl").open("w") as stream:
        for rep in range(a.repetitions):
            for n in sizes:
                offset = rep % len(MODES)
                for mode in MODES[offset:] + MODES[:offset]:
                    directory = out/f"r{rep+1}-{n}-{mode}"
                    directory.mkdir()
                    row = scenario(RELEASE, directory, mode, n)
                    if row.get("after_hwm_kib", 0) > 512*1024:
                        raise RuntimeError("Observed RSS budget exceeded")
                    row["repetition"] = rep+1
                    rows.append(row)
                    stream.write(json.dumps(row)+"\n")
                    stream.flush()
                    print(n, mode, "PASS", flush=True)
    summary = []
    for n in sizes:
        for mode in MODES:
            selected = [r for r in rows if r["mode"] == mode and r["count"] == n]
            if len(selected) != a.repetitions:
                raise RuntimeError("Incomplete repetitions")
            item = dict(mode=mode, count=n)
            for key in ("build_us", "sort_us", "read_us", "random_us",
                        "free_us", "rss_delta_kib", "after_hwm_kib"):
                if key in selected[0]:
                    values = [r[key] for r in selected]
                    item[key] = dict(min=min(values), median=statistics.median(values),
                                     max=max(values))
            summary.append(item)
    (out/"summary.json").write_text(json.dumps(summary, indent=2))
    (out/"status.json").write_text(json.dumps(dict(schema_version=1, lab=30,
        status="PASS", expected=len(sizes)*len(MODES)*a.repetitions,
        executed=len(rows)), indent=2))
    print(f"PASS: {len(rows)} scenarios; {out}")


if __name__ == "__main__":
    main()
