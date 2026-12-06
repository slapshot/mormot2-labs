"""Gate single writer: contabilita', parita' fixture, rollback e HeapTrc."""
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path
from contextlib import closing
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

LAB="23c-single-writer"
BIN=binary_path(LAB)
KEYS="rows producers capacity chunk accepted taken committed transactions peak producer_waits consumer_waits elapsed_us commit_us max_commit_us fault".split()

def verify(db, output, n, producers, capacity, chunk, fault=False):
    lines=[l for l in output.splitlines() if l.startswith("RESULT ")]
    if len(lines)!=1: raise AssertionError(output)
    values=list(map(int,lines[0].split()[1:]))
    if len(values)!=len(KEYS): raise AssertionError(lines[0])
    r=dict(zip(KEYS,values))
    if (r["rows"],r["producers"],r["capacity"],r["chunk"],r["fault"])!=(n,producers,capacity,chunk,int(fault)):
        raise AssertionError(r)
    if not (0<r["peak"]<=capacity and 0<r["committed"]<=r["taken"]<=r["accepted"]<=n and
            0<=r["max_commit_us"]<=r["commit_us"]<=r["elapsed_us"] and r["elapsed_us"]>0 and
            min(r["producer_waits"],r["consumer_waits"])>=0):
        raise AssertionError(r)
    if fault:
        if r["committed"]!=chunk or r["transactions"]!=1 or r["taken"]!=min(n,2*chunk):
            raise AssertionError(r)
    elif not (r["committed"]==r["taken"]==r["accepted"]==n and r["transactions"]==(n+chunk-1)//chunk):
        raise AssertionError(r)
    if "JOURNAL_MODE wal" not in output or "SYNCHRONOUS 2" not in output: raise AssertionError(output)
    with closing(sqlite3.connect(db.resolve().as_uri()+"?mode=ro",uri=True)) as c:
        if c.execute("PRAGMA integrity_check").fetchall()!=[("ok",)]: raise AssertionError("integrity")
        if c.execute("PRAGMA journal_mode").fetchone()!=("wal",): raise AssertionError("journal")
        if not any(x[1]=="UX_Writer_SeqNo" and x[2]==1 for x in c.execute("PRAGMA index_list('WriterRow')")): raise AssertionError("unique index")
        count=previous=0
        for seq,sensor,amount in c.execute("SELECT SeqNo,Sensor,Amount FROM WriterRow ORDER BY SeqNo"):
            if not (previous<seq<=n and sensor==(seq-1)%128 and amount==(seq-1)%20001-10000):
                raise AssertionError((seq,sensor,amount))
            previous=seq; count+=1
        if count!=r["committed"]: raise AssertionError("persisted count mismatch")
    r["rows_per_s"]=r["committed"]*1e6/r["elapsed_us"]
    r["verified"]=True
    return r

class Lab23cTests(unittest.TestCase):
    def check(self,n,producers,capacity,chunk,fault=False):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.db"; heap=Path(tmp)/"heap.log"
            args=[str(BIN),str(db),str(n),str(producers),str(capacity),str(chunk)]
            if fault: args.append("rollback")
            p=subprocess.run(args,capture_output=True,text=True,env=heaptrc_environment(heap),timeout=60)
            report=read_heaptrc(heap)
            self.assertEqual(p.returncode,3 if fault else 0,p.stdout+p.stderr+report)
            self.assertTrue(heaptrc_report_clean(report),report)
            verify(db,p.stdout,n,producers,capacity,chunk,fault)
    def test_exact_once_and_partial_batch(self):
        for workers in (1,2,4,8):
            for capacity in (1,17,128):
                with self.subTest(workers=workers,capacity=capacity):
                    self.check(257,workers,capacity,37)
    def test_cancel_rollback_with_waiting_producers(self):
        for cap in (1,17,512):
            with self.subTest(capacity=cap): self.check(1000,4,cap,37,True)
    def test_refuse_existing(self):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"existing.db"; heap=Path(tmp)/"heap.log"; db.write_bytes(b"keep")
            p=subprocess.run([str(BIN),str(db),"257","4","17","37"],capture_output=True,text=True,env=heaptrc_environment(heap),timeout=30)
            self.assertEqual(p.returncode,1,p.stdout+p.stderr)
            self.assertEqual(db.read_bytes(),b"keep")
            self.assertTrue(heaptrc_report_clean(read_heaptrc(heap)))
