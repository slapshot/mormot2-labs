"""Oracle completo della fixture, inclusi record non modificati e indici."""
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

LAB = "23d-populated-db"
BIN = binary_path(LAB)
OPS = ("insert", "update-amount", "update-sensor")
MODES = ("orm", "batch", "raw-reuse")
PROFILES = ("base", "compound", "covering")

def verify_db(path, seed, count, op, profile, fault=False):
    # Oracolo set-based indipendente dal mapping Pascal. Scansione completa
    # con confronto NULL-safe; nessun campionamento dei record invariati.
    total = seed + (count if op == "insert" and not fault else 0)
    stride = max(1, seed // count)
    selected = f"((ID-1)%{stride}=0 AND (ID-1)/{stride}<{count})"
    amount = "(ID-1)%20001-10000"
    sensor = "(ID-1)%128"
    if not fault and op == "update-amount":
        amount += f"+CASE WHEN {selected} THEN 100000 ELSE 0 END"
    if not fault and op == "update-sensor":
        sensor = f"(({sensor})+CASE WHEN {selected} THEN 1 ELSE 0 END)%128"
    label = "CASE (ID-1)%4 WHEN 0 THEN 'camera' WHEN 1 THEN 'caffè' WHEN 2 THEN 'l''ospite' ELSE '' END"
    with closing(sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True)) as db:
        if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise AssertionError("integrity_check")
        if db.execute("PRAGMA journal_mode").fetchone() != ("wal",):
            raise AssertionError("journal mode")
        expected = {"UX_Growth_SeqNo": (1, ["SeqNo"])}
        if profile == "compound":
            expected["IX_Growth_SensorSeq"] = (0, ["Sensor","SeqNo"])
        if profile == "covering":
            expected["IX_Growth_Cover"] = (0, ["Sensor","SeqNo","Amount"])
        indexes = {r[1]: (r[2], [i[2] for i in db.execute("PRAGMA index_info("+r[1]+")")])
                   for r in db.execute("PRAGMA index_list('GrowthRow')")}
        if indexes != expected:
            raise AssertionError((indexes,expected))
        actual, bad = db.execute(f"""SELECT count(*), coalesce(sum(
          CASE WHEN ID<1 OR ID>{total} OR SeqNo IS NOT ID
          OR Amount IS NOT ({amount}) OR Sensor IS NOT ({sensor})
          OR LabelText IS NOT ({label}) THEN 1 ELSE 0 END),0)
          FROM GrowthRow""").fetchone()
        if (actual,bad) != (total,0):
            raise AssertionError(f"Expected {total} rows, got {actual}, invalid={bad}")
        page_size = db.execute("PRAGMA page_size").fetchone()[0]
        pages = db.execute("PRAGMA page_count").fetchone()[0]
        free = db.execute("PRAGMA freelist_count").fetchone()[0]
        return dict(final_rows=actual,verified_rows=actual,db_bytes=pages*page_size,final_pages=pages,final_free=free)

def verify(path, output, seed, count, chunk, op, mode, profile):
    lines = [l for l in output.splitlines() if l.startswith("RESULT ")]
    if len(lines) != 1:
        raise AssertionError(output)
    a,b,c,d,e,f,rows,chunks,elapsed,commit,max_commit=lines[0].split()[1:]
    if (int(a),int(b),int(c),d,e,f) != (seed,count,chunk,op,mode,profile):
        raise AssertionError(lines[0])
    rows,chunks,elapsed,commit,max_commit=map(int,(rows,chunks,elapsed,commit,max_commit))
    if rows!=count or chunks!=(count+chunk-1)//chunk or not 0<=max_commit<=commit<=elapsed or elapsed<=0:
        raise AssertionError(lines[0])
    settings={}
    for l in output.splitlines():
        if l.startswith(("SQLITE_VERSION ","SQLITE_SOURCE_ID ","JOURNAL_MODE ","LOCKING_MODE ","SYNCHRONOUS ","PAGE_SIZE ","CACHE_SIZE ","WAL_AUTOCHECKPOINT ","RESULT_CACHE ","SETUP_US ","CHECKPOINT_US ","PAGES_BEFORE ","FREE_BEFORE ","PAGES_AFTER ","FREE_AFTER ")):
            k,v=l.split(" ",1)
            if k in settings: raise AssertionError("duplicate setting "+k)
            settings[k]=v
    if any(settings.get(k)!=v for k,v in dict(JOURNAL_MODE="wal",LOCKING_MODE="normal",SYNCHRONOUS="2",WAL_AUTOCHECKPOINT="1000",RESULT_CACHE="0").items()):
        raise AssertionError(settings)
    options=sorted(l[15:] for l in output.splitlines() if l.startswith("COMPILE_OPTION "))
    if not options: raise AssertionError("Missing compile options")
    r=verify_db(path,seed,count,op,profile)
    if (r["final_pages"],r["final_free"],r["db_bytes"]) != (int(settings["PAGES_AFTER"]),int(settings["FREE_AFTER"]),int(settings["PAGES_AFTER"])*int(settings["PAGE_SIZE"])):
        raise AssertionError("Page accounting")
    if not 0<=int(settings["FREE_BEFORE"])<=int(settings["PAGES_BEFORE"]) or min(int(settings["SETUP_US"]),int(settings["CHECKPOINT_US"]))<0:
        raise AssertionError("Invalid setup/size metrics")
    r.update(seed=seed,rows=count,chunk=chunk,operation=op,mode=mode,index=profile,chunks=chunks,
             elapsed_us=elapsed,commit_us=commit,max_commit_us=max_commit,rows_per_s=count*1e6/elapsed,
             setup_us=int(settings["SETUP_US"]),checkpoint_us=int(settings["CHECKPOINT_US"]),
             before_bytes=int(settings["PAGES_BEFORE"])*int(settings["PAGE_SIZE"]),
             before_free=int(settings["FREE_BEFORE"]),sqlite_version=settings["SQLITE_VERSION"],
             sqlite_source_id=settings["SQLITE_SOURCE_ID"],page_size=int(settings["PAGE_SIZE"]),
             cache_size=int(settings["CACHE_SIZE"]),compile_options="|".join(options),verified=True)
    return r

class Lab23dTests(unittest.TestCase):
    def checked(self,seed,count,chunk,op,mode,profile,fault=False):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.sqlite"; heap=Path(tmp)/"heap.log"
            args=[str(BIN),str(db),str(seed),str(count),str(chunk),op,mode,profile]
            if fault: args.append("rollback")
            p=subprocess.run(args,capture_output=True,text=True,encoding="utf-8",env=heaptrc_environment(heap),timeout=60)
            report=read_heaptrc(heap)
            self.assertEqual(p.returncode,1 if fault else 0,p.stdout+p.stderr+report)
            self.assertTrue(heaptrc_report_clean(report),report)
            if fault:
                self.assertIn("Injected rollback before commit",p.stderr)
                verify_db(db,seed,count,op,profile,True)
            else:
                verify(db,p.stdout,seed,count,chunk,op,mode,profile)

    def test_all_modes_profiles_operations(self):
        for op in OPS:
            for mode in MODES:
                for profile in PROFILES:
                    with self.subTest(op=op,mode=mode,profile=profile):
                        self.checked(1024,131,37,op,mode,profile)
    def test_empty_insert(self):
        for mode in MODES:
            with self.subTest(mode=mode):
                self.checked(0,131,37,"insert",mode,"base")
    def test_rollback_preserves_seed(self):
        for op in OPS:
            for mode in MODES:
                with self.subTest(op=op,mode=mode):
                    self.checked(1024,131,37,op,mode,"covering",True)
    def test_refuse_existing(self):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.sqlite"; heap=Path(tmp)/"heap.log"; db.write_bytes(b"keep")
            p=subprocess.run([str(BIN),str(db),"1024","131","37","insert","batch","base"],
                             capture_output=True,text=True,env=heaptrc_environment(heap),timeout=30)
            self.assertEqual(p.returncode,1,p.stdout+p.stderr)
            self.assertEqual(db.read_bytes(),b"keep")
            self.assertTrue(heaptrc_report_clean(read_heaptrc(heap)))
