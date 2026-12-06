#!/usr/bin/env python3
"""Campagna letture SQLite a cache calda; oracle indipendente e manifest."""
import argparse
import csv
import hashlib
import json
import os
import platform
import random
import statistics
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "labs/tests"))
from test_lab23b_sqlite_read import INDEXES, MODES, verify

BIN = ROOT / "build/benchmarks/23b-sqlite-read/23b-sqlite-read"


def command(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def dump(path, obj):
    path.write_text(json.dumps(obj, indent=2, ensure_ascii=False)+"\n", encoding="utf-8")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sizes", type=int, nargs="+", default=[10000,100000,1000000])
    p.add_argument("--indexes", choices=INDEXES, nargs="+", default=list(INDEXES))
    p.add_argument("--repetitions", type=int, default=5)
    p.add_argument("--result-cache", choices=["on","off"], default="off")
    p.add_argument("--seed", type=int, default=23)
    p.add_argument("--timeout", type=int, default=600)
    p.add_argument("--keep-db", action="store_true")
    a=p.parse_args()
    if not (all(256<=n<=1000000 for n in a.sizes) and 1<=a.repetitions<=20 and 1<=a.timeout<=3600
            and len(set(a.sizes))==len(a.sizes) and len(set(a.indexes))==len(a.indexes)):
        p.error("Invalid campaign")
    if command("git","status","--porcelain","--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean")
    out=ROOT/"build/lab23b-results"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True)
    print("RESULT_DIR",out,flush=True)
    env=dict(os.environ,LAB_BUILD_PROFILE="benchmark",LAB_MEMORY_MANAGER="rtl",LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC",None)
    with (out/"build.log").open("wb") as log:
        subprocess.run(["bash","scripts/build-labs.sh","23b-sqlite-read"],cwd=ROOT,env=env,
                       stdout=log,stderr=subprocess.STDOUT,check=True)
    mormot=Path(os.environ["MORMOT_DIR"])
    fpc=os.environ.get("FPC_BIN","fpc")
    meta=dict(args=vars(a),git=command("git","rev-parse","HEAD"),mormot=command("git","-C",str(mormot),"rev-parse","HEAD"),
              fpc=command(fpc,"-iV"),profile="-O2 RTL",platform=platform.platform(),cpu_affinity=sorted(os.sched_getaffinity(0)),
              cpu_model=next((l.split(":",1)[1].strip() for l in Path("/proc/cpuinfo").read_text().splitlines() if l.startswith("model name")),"unknown"),
              load=os.getloadavg(),binary_sha256=sha(BIN),static_sqlite_sha256=sha(mormot/"static/x86_64-linux/sqlite3.o"))
    try:
        meta["filesystem"]=command("findmnt","-T",str(out),"-no","FSTYPE")
    except (OSError,subprocess.CalledProcessError):
        meta["filesystem"]="unknown"
    dump(out/"metadata.json",meta)
    cases=[(n,index) for n in a.sizes for index in a.indexes]
    random.Random(a.seed).shuffle(cases)
    records=[]; failures=[]; configuration=None
    try:
        for n,index in cases:
            case=out/f"n{n}-{index}"
            case.mkdir()
            db=case/"fixture.sqlite"
            log=case/"run.log"
            with log.open("wb") as f:
                subprocess.run([str(BIN),str(db),str(n),index,str(a.repetitions),a.result_cache],cwd=ROOT,env=env,
                               stdout=f,stderr=subprocess.STDOUT,check=True,timeout=a.timeout)
            output=log.read_text(encoding="utf-8")
            config=sorted(l for l in output.splitlines() if l.startswith(("SQLITE_VERSION ","SQLITE_SOURCE_ID ","PAGE_SIZE ","CACHE_SIZE ","COMPILE_OPTION ","RESULT_CACHE ")))
            if len(config)<5:
                raise ValueError("Missing runtime configuration")
            if configuration is None:
                configuration=config
                dump(out/"runtime.json",configuration)
            elif configuration!=config:
                raise ValueError("Runtime configuration drift")
            results,plans=verify(db,output,n,a.repetitions,index,a.result_cache)
            size=db.stat().st_size
            dump(case/"plans.json",plans)
            for r in results:
                r.update(size=n,index=index,db_bytes=size,verified=True,result_cache=a.result_cache)
            dump(case/"results.json",results)
            records.extend(results)
            with (out/"runs.jsonl").open("a",encoding="utf-8") as f:
                for r in results:
                    f.write(json.dumps(r)+"\n")
            print(f"n={n:8} index={index:8} {len(results)}/{len(MODES)*a.repetitions} VERIFIED; db={size} bytes",flush=True)
            if not a.keep_db:
                # Il writer e il reader sono chiusi. Non toccare altri percorsi.
                for suffix in ("","-wal","-shm"):
                    Path(str(db)+suffix).unlink(missing_ok=True)
    except Exception as exc:
        failures.append(str(exc))
        raise
    finally:
        dump(out/"failures.json",failures)
        if records:
            with (out/"runs.csv").open("w",newline="",encoding="utf-8") as f:
                w=csv.DictWriter(f,fieldnames=list(records[0])); w.writeheader(); w.writerows(records)
        summary=[]
        for n,index in sorted(cases):
            for q,m in MODES:
                group=[r for r in records if (r["size"],r["index"],r["query"],r["mode"])==(n,index,q,m)]
                if group:
                    times=[r["us_per_query"] for r in group]
                    summary.append(dict(size=n,index=index,query=q,mode=m,n=len(group),rows=group[0]["rows"],
                                        us_median=statistics.median(times),us_min=min(times),us_max=max(times),
                                        db_bytes=group[0]["db_bytes"],result_cache=a.result_cache))
        dump(out/"summary.json",summary)
    expected=len(cases)*len(MODES)*a.repetitions
    if len(records)!=expected:
        raise RuntimeError("Incomplete campaign")
    print(f"PASS {len(records)}/{expected} verified measurements: {out}",flush=True)


if __name__=="__main__":
    main()
