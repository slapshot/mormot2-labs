#!/usr/bin/env python3
"""Single writer, synthetic fixtures, WAL FULL, bounded queue."""
import argparse
import csv
import hashlib
import itertools
import json
import os
import platform
import random
import statistics
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"labs/tests"))
from test_lab23c_single_writer import LAB,verify

BIN=ROOT/"build/benchmarks"/LAB/LAB

def cmd(*args):
    return subprocess.check_output(args,cwd=ROOT,text=True).strip()

def dump(path,obj):
    path.write_text(json.dumps(obj,indent=2)+"\n",encoding="utf-8")

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--rows",type=int,default=100000)
    p.add_argument("--producers",type=int,nargs="+",default=[1,2,4,8])
    p.add_argument("--capacities",type=int,nargs="+",default=[1024,8192])
    p.add_argument("--chunks",type=int,nargs="+",default=[100,1000,10000])
    p.add_argument("--repetitions",type=int,default=3)
    p.add_argument("--seed",type=int,default=23)
    p.add_argument("--timeout",type=int,default=180)
    p.add_argument("--keep-db",action="store_true")
    a=p.parse_args()
    if not (1<=a.rows<=1000000 and 1<=a.repetitions<=20 and 1<=a.timeout<=3600):
        p.error("Invalid campaign")
    for values,maximum in ((a.producers,32),(a.capacities,65536),(a.chunks,10000)):
        if len(values)!=len(set(values)) or any(not 1<=v<=maximum for v in values):
            p.error("Invalid or duplicated case")
    if cmd("git","status","--porcelain","--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean")
    out=ROOT/"build/lab23c-results"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True)
    print("RESULT_DIR",out,flush=True)
    env=dict(os.environ,LAB_BUILD_PROFILE="benchmark",LAB_MEMORY_MANAGER="rtl",LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC",None)
    with (out/"build.log").open("wb") as log:
        subprocess.run(["bash","scripts/build-labs.sh",LAB],cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
    mormot=Path(os.environ["MORMOT_DIR"])
    fpc=os.environ.get("FPC_BIN","fpc")
    metadata=dict(args=vars(a),git=cmd("git","rev-parse","HEAD"),mormot=cmd("git","-C",str(mormot),"rev-parse","HEAD"),
                  fpc=cmd(fpc,"-iV"),profile="-O2 RTL",platform=platform.platform(),cpu_affinity=sorted(os.sched_getaffinity(0)),
                  cpu_model=next((l.split(":",1)[1].strip() for l in Path("/proc/cpuinfo").read_text().splitlines() if l.startswith("model name")),"unknown"),
                  load=os.getloadavg(),binary_sha256=sha(BIN),sqlite_object_sha256=sha(mormot/"static/x86_64-linux/sqlite3.o"))
    try: metadata["filesystem"]=cmd("findmnt","-T",str(out),"-no","FSTYPE")
    except (OSError,subprocess.CalledProcessError): metadata["filesystem"]="unknown"
    dump(out/"metadata.json",metadata)
    cases=list(itertools.product(a.producers,a.capacities,a.chunks,range(1,a.repetitions+1)))
    random.Random(a.seed).shuffle(cases)
    records=[]; failures=[]; config=None
    try:
        for w,cap,ch,rep in cases:
            case=out/f"p{w}-q{cap}-b{ch}-r{rep}"
            case.mkdir()
            db=case/"fixture.sqlite"
            log=case/"run.log"
            with log.open("wb") as l:
                subprocess.run([str(BIN),str(db),str(a.rows),str(w),str(cap),str(ch)],cwd=ROOT,env=env,
                               stdout=l,stderr=subprocess.STDOUT,check=True,timeout=a.timeout)
            output=log.read_text(encoding="utf-8")
            observed=sorted(l for l in output.splitlines() if l.startswith(("SQLITE_VERSION ","SQLITE_SOURCE_ID ","JOURNAL_MODE ","SYNCHRONOUS ")))
            if len(observed)!=4: raise RuntimeError("Missing runtime configuration")
            if config is None: config=observed; dump(out/"runtime.json",config)
            elif observed!=config: raise RuntimeError("Runtime configuration drift")
            row=verify(db,output,a.rows,w,cap,ch)
            row.update(repetition=rep,db_bytes=db.stat().st_size)
            dump(case/"result.json",row)
            records.append(row)
            with (out/"runs.jsonl").open("a",encoding="utf-8") as l: l.write(json.dumps(row)+"\n")
            print(f"p={w} q={cap} chunk={ch} rep={rep}: {row['rows_per_s']:.0f} rows/s; peak={row['peak']}; VERIFIED",flush=True)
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
        for w,cap,ch in sorted(set((r["producers"],r["capacity"],r["chunk"]) for r in records)):
            group=[r for r in records if (r["producers"],r["capacity"],r["chunk"])==(w,cap,ch)]
            speeds=[r["rows_per_s"] for r in group]
            summary.append(dict(producers=w,capacity=cap,chunk=ch,n=len(group),median_rows_per_s=statistics.median(speeds),
                min_rows_per_s=min(speeds),max_rows_per_s=max(speeds),peak=max(r["peak"] for r in group),
                median_producer_waits=statistics.median(r["producer_waits"] for r in group),
                median_consumer_waits=statistics.median(r["consumer_waits"] for r in group),
                max_commit_us=max(r["max_commit_us"] for r in group)))
        dump(out/"summary.json",summary)
    if len(records)!=len(cases): raise RuntimeError("Incomplete campaign")
    print(f"PASS {len(records)}/{len(cases)} verified measurements: {out}",flush=True)

if __name__=="__main__": main()
