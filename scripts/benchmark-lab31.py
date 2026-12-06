#!/usr/bin/env python3
"""Campagna seriale di compressione con oracle byte/digest e gzip."""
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
sys.path.insert(0, str(ROOT/"labs/tests"))
from test_lab31_compression import LAB, RELEASE, CODECS, FIXTURES, scenario


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--output", default="lab31-results")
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
    sizes = (1024,) if a.smoke else (1024, 65536, 1048576, 16777216)
    mormot = Path(os.environ.get("MORMOT_DIR",
                 ""))
    def cmd(args, cwd=ROOT):
        return subprocess.check_output(args, cwd=cwd, text=True).strip()
    prov = dict(schema_version=1, lab=31, repo=cmd(["git", "rev-parse", "HEAD"]),
                mormot=cmd(["git", "rev-parse", "HEAD"], mormot),
                fpc=cmd([os.environ.get("FPC_BIN", "fpc"), "-iV"]),
                binary_sha256=hashlib.sha256(RELEASE.read_bytes()).hexdigest(),
                platform=platform.platform(), cpu_count=os.cpu_count(),
                profile="-O2 RTL no HeapTrc", sizes=sizes, codecs=CODECS,
                fixtures=FIXTURES, seed=313031, repetitions=a.repetitions,
                warmup="none: cold fresh subprocess", zstd="DEFERRED pinned wrapper")
    (out/"provenance.json").write_text(json.dumps(prov, indent=2))
    rows = []
    with (out/"results.jsonl").open("w") as stream:
        for rep in range(a.repetitions):
            offset = rep % len(CODECS)
            for n in sizes:
                for kind in FIXTURES:
                    for codec in CODECS[offset:] + CODECS[:offset]:
                        directory = out/f"r{rep+1}-{n}-{kind}-{codec}"
                        directory.mkdir()
                        row = scenario(RELEASE, directory, codec, kind, n)
                        if row["after_hwm_kib"] > 512*1024:
                            raise RuntimeError("Observed RSS budget exceeded")
                        row["repetition"] = rep+1
                        rows.append(row)
                        stream.write(json.dumps(row)+"\n")
                        stream.flush()
                        print(n, kind, codec, "PASS", flush=True)
    summary = []
    for n in sizes:
        for kind in FIXTURES:
            for codec in CODECS:
                selected = [r for r in rows if r["original_bytes"] == n and
                            r["fixture"] == kind and r["codec"] == codec]
                if len(selected) != a.repetitions:
                    raise RuntimeError("Incomplete repetitions")
                if len({r["source_sha256"] for r in selected}) != 1:
                    raise RuntimeError("Fixture drift")
                item = dict(codec=codec, fixture=kind, original_bytes=n)
                for key in ("encoded_bytes", "ratio", "encode_us", "decode_us",
                            "encode_mib_s", "decode_mib_s", "rss_delta_kib", "after_hwm_kib"):
                    values = [r[key] for r in selected if r[key] is not None]
                    item[key] = (dict(min=min(values), median=statistics.median(values),
                                      max=max(values)) if values else None)
                item["stored_count"] = sum(r["stored"] for r in selected)
                summary.append(item)
    (out/"summary.json").write_text(json.dumps(summary, indent=2))
    (out/"status.json").write_text(json.dumps(dict(schema_version=1, lab=31,
        status="PASS", expected=len(sizes)*len(FIXTURES)*len(CODECS)*a.repetitions,
        executed=len(rows), optional=dict(zstd="DEFERRED")), indent=2))
    print(f"PASS: {len(rows)} scenarios; {out}")


if __name__ == "__main__":
    main()
