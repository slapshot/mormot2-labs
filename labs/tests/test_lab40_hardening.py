"""Independent oracle for durable ingestion and process-crash recovery."""
import contextlib
import json
import os
import shutil
import signal
import sqlite3
import tempfile
import unittest
from pathlib import Path
from test_lab23f_backup import ROOT, native, field, require

LAB = "40-hardening"
DEBUG = os.environ.get("LAB40_RELEASE") != "1"
BINARY = ROOT / ("build/labs" if DEBUG else "build/benchmarks") / LAB / LAB


@contextlib.contextmanager
def fixture(name):
    with tempfile.TemporaryDirectory() as tmp:
        d = Path(tmp)
        try:
            yield d
        finally:
            output = os.environ.get("LAB40_EVIDENCE")
            if output:
                target = Path(output) / name
                target.mkdir(parents=True, exist_ok=False)
                # Export only text evidence, never sqlite files or journals.
                for p in d.iterdir():
                    if p.is_file() and p.suffix in (".log", ".heap", ".json"):
                        shutil.copyfile(p, target / p.name)


def invoke(d, mode):
    log = native(BINARY, d, (mode,), mode, DEBUG)
    require("PASS Lab 40 " + mode in log.splitlines(), "PASS marker")
    return log


def oracle(d, rows, work, enabled=(1,1), label="oracle"):
    path = d / "ingest.db"
    require(path.is_file(), "Missing DB")
    # Read-write reopen for SQLite hot-journal recovery after SIGKILL.
    # Never use immutable=1 or skip recovery; fixture only.
    with contextlib.closing(sqlite3.connect(path.resolve().as_uri()+"?mode=rw", uri=True)) as db:
        integrity = db.execute("PRAGMA integrity_check").fetchall()
        fk = db.execute("PRAGMA foreign_key_check").fetchall()
        observations = db.execute("SELECT producer,event_id,asset,value FROM observation ORDER BY producer,event_id").fetchall()
        pending = db.execute("SELECT producer,event_id FROM pending ORDER BY producer,event_id").fetchall()
        generations = db.execute("SELECT asset,generation FROM evaluation_work ORDER BY asset").fetchall()
        grants = db.execute("SELECT enabled FROM grant_scope ORDER BY producer").fetchall()
    (d/(label+".json")).write_text(json.dumps(dict(integrity=integrity,foreign_keys=fk,observations=observations,pending=pending,work=generations,grants=grants),indent=2))
    require(integrity==[("ok",)] and fk==[], "SQLite integrity")
    require(observations==rows, "Observation oracle")
    require(pending==[r[:2] for r in rows], "Pending oracle")
    require(generations==work, "Generation oracle")
    require(grants==[(v,) for v in enabled], "Grant oracle")


class Lab40Tests(unittest.TestCase):
    def test_policy_dedup_scope_revocation_and_drain(self):
        with fixture("policy") as d:
            invoke(d,"seed")
            invoke(d,"policy")
            oracle(d,[(1,1,10,42),(2,1,20,42)],[(10,1),(20,1)],(0,1))

    def test_crash_before_commit_then_retry(self):
        with fixture("before") as d:
            invoke(d,"seed")
            log=native(BINARY,d,("crash-before",),"crash-before",False,expected=-signal.SIGKILL)
            require("CRASH_BEFORE_COMMIT" in log.splitlines(),"Crash marker")
            oracle(d,[],[(10,0),(20,0)],label="pre-retry")
            invoke(d,"recover-before")
            oracle(d,[(1,1,10,42)],[(10,1),(20,0)])

    def test_crash_after_commit_then_retry(self):
        with fixture("after") as d:
            invoke(d,"seed")
            log=native(BINARY,d,("crash-after",),"crash-after",False,expected=-signal.SIGKILL)
            require("CRASH_AFTER_COMMIT" in log.splitlines(),"Crash marker")
            oracle(d,[(1,1,10,42)],[(10,1),(20,0)],label="pre-retry")
            invoke(d,"recover-after")
            oracle(d,[(1,1,10,42)],[(10,1),(20,0)])

    def test_bounded_workload(self):
        with fixture("workload") as d:
            invoke(d,"seed")
            log=invoke(d,"workload")
            times={k:int(field(log,k)) for k in ("ACCEPT_US","REPLAY_US")}
            require(all(v>=0 for v in times.values()),"Timer")
            (d/"summary.json").write_text(json.dumps(dict(events=200,replays=200,**times)))
            oracle(d,[(1,i,10,i%101) for i in range(1,201)],[(10,200),(20,0)])
            print("LAB40",times,flush=True)
