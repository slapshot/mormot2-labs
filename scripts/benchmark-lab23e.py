#!/usr/bin/env python3
"""Relational SQLite projections, N+1, plans and exact DTO oracle."""
import argparse
import csv
import hashlib
import itertools
import json
import os
import platform
import random
import sqlite3
import statistics
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"labs/tests"))
from test_lab23e_relational_queries import LAB,PROFILES,verify
BIN=ROOT/"build/benchmarks"/LAB/LAB
def cmd(*args):
    return subprocess.check_output(args,cwd=ROOT,text=True).strip()
def dump(path,obj):
    path.write_text(json.dumps(obj,indent=2)+"\n",encoding="utf-8")
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sizes",type=int,nargs="+",default=[10000,100000,1000000])
    p.add_argument("--indexes",choices=PROFILES,nargs="+",default=list(PROFILES))
    p.add_argument("--repetitions",type=int,default=5)
    p.add_argument("--seed",type=int,default=23)
    p.add_argument("--timeout",type=int,default=300)
    p.add_argument("--keep-db",action="store_true")
    a=p.parse_args()
    if not (all(256<=n<=5000000 for n in a.sizes) and 1<=a.repetitions<=20 and 1<=a.timeout<=3600
            and all(len(v)==len(set(v)) for v in (a.sizes,a.indexes))):
        p.error("Invalid or duplicated case")
    if cmd("git","status","--porcelain","--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean")
    out=ROOT/"build/lab23e-results"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True)
    print("RESULT_DIR",out,flush=True)
    env=dict(os.environ,LAB_BUILD_PROFILE="benchmark",LAB_MEMORY_MANAGER="rtl",LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC",None)
    with (out/"build.log").open("wb") as log:
        subprocess.run(["bash","scripts/build-labs.sh",LAB],cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
    mormot=Path(os.environ["MORMOT_DIR"])
    fpc=os.environ.get("FPC_BIN","fpc")
    meta=dict(args=vars(a),git=cmd("git","rev-parse","HEAD"),mormot=cmd("git","-C",str(mormot),"rev-parse","HEAD"),
              fpc=cmd(fpc,"-iV"),profile="-O2 RTL",platform=platform.platform(),python_sqlite=sqlite3.sqlite_version,
              cpu_affinity=sorted(os.sched_getaffinity(0)),load=os.getloadavg(),
              cpu_model=next((l.split(":",1)[1].strip() for l in Path("/proc/cpuinfo").read_text().splitlines() if l.startswith("model name")),"unknown"),
              binary_sha256=sha(BIN),sqlite_object_sha256=sha(mormot/"static/x86_64-linux/sqlite3.o"))
    try: meta["filesystem"]=cmd("findmnt","-T",str(out),"-no","FSTYPE")
    except (OSError,subprocess.CalledProcessError): meta["filesystem"]="unknown"
    dump(out/"metadata.json",meta)
    cases=list(itertools.product(a.sizes,a.indexes))
    random.Random(a.seed).shuffle(cases)
    records=[]; failures=[]; runtime=None
    try:
        for n,idx in cases:
            case=out/f"n{n}-{idx}"; case.mkdir()
            db=case/"fixture.sqlite"; log=case/"run.log"
            with log.open("wb") as l:
                subprocess.run([str(BIN),str(db),str(n),idx,str(a.repetitions)],cwd=ROOT,env=env,
                               stdout=l,stderr=subprocess.STDOUT,check=True,timeout=a.timeout)
            rr,observed,plans=verify(db,log.read_text(encoding="utf-8"),n,idx,a.repetitions)
            if runtime is None: runtime=observed; dump(out/"runtime.json",runtime)
            elif runtime!=observed: raise RuntimeError("Runtime drift")
            if db.stat().st_size!=rr[0]["db_bytes"]: raise RuntimeError("DB file size mismatch")
            dump(case/"results.json",rr); dump(case/"plans.json",plans)
            records.extend(rr)
            with (out/"runs.jsonl").open("a",encoding="utf-8") as l:
                for r in rr: l.write(json.dumps(r)+"\n")
            print(f"n={n} index={idx}: {len(rr)}/{10*a.repetitions} VERIFIED; DB={rr[0]['db_bytes']} bytes",flush=True)
            if not a.keep_db:
                for suffix in ("","-wal","-shm"): Path(str(db)+suffix).unlink(missing_ok=True)
    except Exception as e:
        failures.append(str(e)); raise
    finally:
        dump(out/"failures.json",failures)
        if records:
            with (out/"runs.csv").open("w",newline="",encoding="utf-8") as l:
                w=csv.DictWriter(l,fieldnames=list(records[0])); w.writeheader(); w.writerows(records)
        summary=[]
        keys=("size","index","query","mode")
        for key in sorted(set(tuple(r[k] for k in keys) for r in records)):
            group=[r for r in records if tuple(r[k] for k in keys)==key]
            us=[r["elapsed_us"] for r in group]
            s=dict(zip(keys,key))
            s.update(n=len(group),rows=group[0]["rows"],sql_calls=group[0]["sql_calls"],db_bytes=group[0]["db_bytes"],
                     median_us=statistics.median(us),min_us=min(us),max_us=max(us))
            summary.append(s)
        dump(out/"summary.json",summary)
    expected=len(cases)*10*a.repetitions
    if len(records)!=expected: raise RuntimeError("Incomplete campaign")
    print(f"PASS {len(records)}/{expected} verified measurements: {out}",flush=True)
if __name__=="__main__": main()
