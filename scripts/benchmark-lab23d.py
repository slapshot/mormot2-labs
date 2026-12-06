#!/usr/bin/env python3
"""Populated SQLite: incremental insert and partial update, WAL FULL."""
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
from test_lab23d_populated_db import LAB,OPS,MODES,PROFILES,verify
BIN=ROOT/"build/benchmarks"/LAB/LAB

def cmd(*args):
    return subprocess.check_output(args,cwd=ROOT,text=True).strip()
def dump(path,obj):
    path.write_text(json.dumps(obj,indent=2)+"\n",encoding="utf-8")
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sizes",type=int,nargs="+",default=[1000000])
    p.add_argument("--rows",type=int,default=10000)
    p.add_argument("--chunks",type=int,nargs="+",default=[1000])
    p.add_argument("--operations",choices=OPS,nargs="+",default=list(OPS))
    p.add_argument("--modes",choices=MODES,nargs="+",default=["batch","raw-reuse"])
    p.add_argument("--indexes",choices=PROFILES,nargs="+",default=list(PROFILES))
    p.add_argument("--repetitions",type=int,default=3)
    p.add_argument("--seed",type=int,default=23)
    p.add_argument("--timeout",type=int,default=300)
    p.add_argument("--keep-db",action="store_true")
    a=p.parse_args()
    if not (1<=a.rows<=100000 and 1<=a.repetitions<=20 and 1<=a.timeout<=3600
            and all(0<=n<=10000000 for n in a.sizes) and all(1<=c<=10000 for c in a.chunks)
            and all(len(v)==len(set(v)) for v in (a.sizes,a.chunks,a.operations,a.modes,a.indexes))):
        p.error("Invalid campaign")
    if any(0<n<a.rows for n in a.sizes) and any(op!="insert" for op in a.operations):
        p.error("Update requires seed >= rows")
    if cmd("git","status","--porcelain","--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean")
    out=ROOT/"build/lab23d-results"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True)
    print("RESULT_DIR",out,flush=True)
    env=dict(os.environ,LAB_BUILD_PROFILE="benchmark",LAB_MEMORY_MANAGER="rtl",LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC",None)
    with (out/"build.log").open("wb") as log:
        subprocess.run(["bash","scripts/build-labs.sh",LAB],cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
    mormot=Path(os.environ["MORMOT_DIR"])
    fpc=os.environ.get("FPC_BIN","fpc")
    meta=dict(args=vars(a),git=cmd("git","rev-parse","HEAD"),mormot=cmd("git","-C",str(mormot),"rev-parse","HEAD"),
              fpc=cmd(fpc,"-iV"),profile="-O2 RTL",platform=platform.platform(),
              python_sqlite=sqlite3.sqlite_version,cpu_affinity=sorted(os.sched_getaffinity(0)),
              cpu_model=next((l.split(":",1)[1].strip() for l in Path("/proc/cpuinfo").read_text().splitlines() if l.startswith("model name")),"unknown"),
              load=os.getloadavg(),binary_sha256=sha(BIN),sqlite_object_sha256=sha(mormot/"static/x86_64-linux/sqlite3.o"))
    try: meta["filesystem"]=cmd("findmnt","-T",str(out),"-no","FSTYPE")
    except (OSError,subprocess.CalledProcessError): meta["filesystem"]="unknown"
    dump(out/"metadata.json",meta)
    cases=[c for c in itertools.product(a.sizes,a.chunks,a.operations,a.modes,a.indexes,range(1,a.repetitions+1)) if c[0] or c[2]=="insert"]
    random.Random(a.seed).shuffle(cases)
    records=[]; failures=[]; runtime=None
    try:
        for n,ch,op,mode,idx,rep in cases:
            case=out/f"n{n}-c{ch}-{op}-{mode}-{idx}-r{rep}"
            case.mkdir()
            db=case/"fixture.sqlite"
            log=case/"run.log"
            with log.open("wb") as l:
                subprocess.run([str(BIN),str(db),str(n),str(a.rows),str(ch),op,mode,idx],
                               cwd=ROOT,env=env,stdout=l,stderr=subprocess.STDOUT,check=True,timeout=a.timeout)
            r=verify(db,log.read_text(encoding="utf-8"),n,a.rows,ch,op,mode,idx)
            observed={k:r[k] for k in ("sqlite_version","sqlite_source_id","page_size","cache_size","compile_options")}
            if runtime is None: runtime=observed; dump(out/"runtime.json",runtime)
            elif observed!=runtime: raise RuntimeError("Runtime drift")
            if db.stat().st_size!=r["db_bytes"]: raise RuntimeError("File size differs after checkpoint/close")
            r.update(repetition=rep)
            dump(case/"result.json",r); records.append(r)
            with (out/"runs.jsonl").open("a",encoding="utf-8") as l: l.write(json.dumps(r)+"\n")
            print(f"seed={n} {op} {mode} {idx} c={ch} rep={rep}: {r['rows_per_s']:.0f} rows/s; DB={r['db_bytes']} bytes; VERIFIED",flush=True)
            if not a.keep_db:
                for suffix in ("","-wal","-shm"): Path(str(db)+suffix).unlink(missing_ok=True)
    except Exception as e:
        failures.append(str(e))
        raise
    finally:
        dump(out/"failures.json",failures)
        if records:
            with (out/"runs.csv").open("w",newline="",encoding="utf-8") as l:
                writer=csv.DictWriter(l,fieldnames=list(records[0])); writer.writeheader(); writer.writerows(records)
        summary=[]
        keys=("seed","chunk","operation","mode","index")
        for key in sorted(set(tuple(r[k] for k in keys) for r in records)):
            group=[r for r in records if tuple(r[k] for k in keys)==key]
            s=dict(zip(keys,key)); s["n"]=len(group)
            for k in ("rows_per_s","elapsed_us","commit_us","checkpoint_us","setup_us","before_bytes","db_bytes","final_free"):
                s["median_"+k]=statistics.median(r[k] for r in group)
            s["min_rows_per_s"]=min(r["rows_per_s"] for r in group)
            s["max_rows_per_s"]=max(r["rows_per_s"] for r in group)
            s["max_commit_us"]=max(r["max_commit_us"] for r in group)
            summary.append(s)
        dump(out/"summary.json",summary)
    if len(records)!=len(cases): raise RuntimeError("Incomplete campaign")
    print(f"PASS {len(records)}/{len(cases)} verified measurements: {out}",flush=True)
if __name__=="__main__": main()
