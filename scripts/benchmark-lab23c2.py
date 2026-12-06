#!/usr/bin/env python3
"""Timed batches and admission-to-commit latency. Raw receipts in run.log."""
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
from test_lab23c2_timed_batch import LAB,verify
BIN=ROOT/"build/benchmarks"/LAB/LAB

def cmd(*args):
    return subprocess.check_output(args,cwd=ROOT,text=True).strip()

def dump(path,obj):
    path.write_text(json.dumps(obj,indent=2)+"\n",encoding="utf-8")

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--burst-rows",type=int,default=20000)
    p.add_argument("--paced-rows",type=int,default=400)
    p.add_argument("--pace-ms",type=int,default=2)
    p.add_argument("--producers",type=int,nargs="+",default=[1,4])
    p.add_argument("--queues",choices=["ring","native"],nargs="+",default=["ring","native"])
    p.add_argument("--flush-ms",type=int,nargs="+",default=[0,5,20])
    p.add_argument("--capacity",type=int,default=1024)
    p.add_argument("--chunk",type=int,default=1000)
    p.add_argument("--repetitions",type=int,default=3)
    p.add_argument("--seed",type=int,default=23)
    p.add_argument("--timeout",type=int,default=180)
    p.add_argument("--keep-db",action="store_true")
    a=p.parse_args()
    if not (1<=a.burst_rows<=100000 and 1<=a.paced_rows<=100000 and 1<=a.pace_ms<=100
            and 1<=a.capacity<=65536 and 1<=a.chunk<=10000 and 1<=a.repetitions<=20 and 1<=a.timeout<=3600
            and all(1<=v<=32 for v in a.producers) and all(0<=v<=1000 for v in a.flush_ms)
            and all(len(v)==len(set(v)) for v in (a.producers,a.queues,a.flush_ms))):
        p.error("Invalid or duplicated case")
    if cmd("git","status","--porcelain","--untracked-files=no"):
        raise RuntimeError("Tracked checkout must be clean")
    out=ROOT/"build/lab23c2-results"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    out.mkdir(parents=True)
    print("RESULT_DIR",out,flush=True)
    env=dict(os.environ,LAB_BUILD_PROFILE="benchmark",LAB_MEMORY_MANAGER="rtl",LAB_FORCE_REBUILD="1")
    env.pop("HEAPTRC",None)
    with (out/"build.log").open("wb") as log:
        subprocess.run(["bash","scripts/build-labs.sh",LAB],cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
    mormot=Path(os.environ["MORMOT_DIR"])
    fpc=os.environ.get("FPC_BIN","fpc")
    meta=dict(args=vars(a),git=cmd("git","rev-parse","HEAD"),mormot=cmd("git","-C",str(mormot),"rev-parse","HEAD"),
              fpc=cmd(fpc,"-iV"),profile="-O2 RTL",platform=platform.platform(),cpu_affinity=sorted(os.sched_getaffinity(0)),
              cpu_model=next((l.split(":",1)[1].strip() for l in Path("/proc/cpuinfo").read_text().splitlines() if l.startswith("model name")),"unknown"),
              load=os.getloadavg(),binary_sha256=sha(BIN),sqlite_object_sha256=sha(mormot/"static/x86_64-linux/sqlite3.o"))
    try: meta["filesystem"]=cmd("findmnt","-T",str(out),"-no","FSTYPE")
    except (OSError,subprocess.CalledProcessError): meta["filesystem"]="unknown"
    dump(out/"metadata.json",meta)
    cases=list(itertools.product(("burst","paced"),a.queues,a.producers,a.flush_ms,range(1,a.repetitions+1)))
    random.Random(a.seed).shuffle(cases)
    records=[]; failures=[]; config=None
    try:
        for load,queue,w,flush,rep in cases:
            n,pace=(a.burst_rows,0) if load=="burst" else (a.paced_rows,a.pace_ms)
            case=out/f"{load}-{queue}-p{w}-f{flush}-r{rep}"
            case.mkdir()
            db=case/"fixture.sqlite"
            log=case/"run.log"
            with log.open("wb") as l:
                subprocess.run([str(BIN),str(db),str(n),str(w),str(a.capacity),str(a.chunk),str(flush),str(pace),queue],
                               cwd=ROOT,env=env,stdout=l,stderr=subprocess.STDOUT,check=True,timeout=a.timeout)
            output=log.read_text(encoding="utf-8")
            observed=sorted(l for l in output.splitlines() if l.startswith(("SQLITE_VERSION ","SQLITE_SOURCE_ID ","JOURNAL_MODE ","SYNCHRONOUS ")))
            if len(observed)!=4: raise RuntimeError("Missing runtime configuration")
            if config is None: config=observed; dump(out/"runtime.json",config)
            elif observed!=config: raise RuntimeError("Runtime configuration drift")
            r=verify(db,output,n,w,a.capacity,a.chunk,flush,pace,queue)
            r.update(load=load,repetition=rep,db_bytes=db.stat().st_size)
            dump(case/"result.json",r)
            records.append(r)
            with (out/"runs.jsonl").open("a",encoding="utf-8") as l: l.write(json.dumps(r)+"\n")
            print(f"{load} {queue} p={w} flush={flush} rep={rep}: {r['rows_per_s']:.0f} rec/s; p95={r['latency_p95_us']/1000:.3f} ms; deadline={r['deadline_batches']}; VERIFIED",flush=True)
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
        for load,queue,w,flush in sorted(set((r["load"],r["queue"],r["producers"],r["flush_ms"]) for r in records)):
            group=[r for r in records if (r["load"],r["queue"],r["producers"],r["flush_ms"])==(load,queue,w,flush)]
            s=dict(load=load,queue=queue,producers=w,flush_ms=flush,n=len(group))
            for k in ("rows_per_s","latency_p50_us","latency_p95_us","latency_p99_us","latency_max_us","mean_batch_rows","transactions","deadline_batches","producer_waits"):
                s["median_"+k]=statistics.median(r[k] for r in group)
            s["max_latency_us"]=max(r["latency_max_us"] for r in group)
            s["max_commit_us"]=max(r["max_commit_us"] for r in group)
            summary.append(s)
        dump(out/"summary.json",summary)
    if len(records)!=len(cases): raise RuntimeError("Incomplete campaign")
    print(f"PASS {len(records)}/{len(cases)} verified measurements: {out}",flush=True)

if __name__=="__main__": main()
