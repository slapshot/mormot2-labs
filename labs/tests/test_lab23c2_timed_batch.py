"""Oracle receipts/DB, deadline policy, cancellation and bounded accounting."""
import math
import sqlite3
import statistics
import subprocess
import tempfile
import unittest
from collections import Counter
from contextlib import closing
from pathlib import Path
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

LAB = "23c2-timed-batch"
BIN = binary_path(LAB)
KEYS = "rows producers capacity chunk flush_ms pace_ms queue accepted taken committed transactions peak producer_waits consumer_waits elapsed_us fault".split()


def percentile(values, p):
    # Nearest rank, not interpolation.
    return values[max(0, math.ceil(len(values)*p)-1)]


def verify(db, output, n, producers, capacity, chunk, flush, pace, queue, fault=False):
    lines = [l for l in output.splitlines() if l.startswith("RESULT ")]
    if len(lines) != 1:
        raise AssertionError(output[:4000])
    fields = lines[0].split()[1:]
    if len(fields) != len(KEYS):
        raise AssertionError(lines[0])
    r = {k: v if k == "queue" else int(v) for k, v in zip(KEYS, fields)}
    if tuple(r[k] for k in KEYS[:7]) != (n, producers, capacity, chunk, flush, pace, queue) or r["fault"] != int(fault):
        raise AssertionError(r)
    if not (0 < r["peak"] <= capacity and 0 < r["committed"] <= r["taken"] <= r["accepted"] <= n
            and r["accepted"]-r["taken"] <= capacity and r["elapsed_us"] > 0
            and min(r["producer_waits"],r["consumer_waits"]) >= 0):
        raise AssertionError(r)
    if fault:
        if r["transactions"] != 1 or r["committed"] >= r["taken"]:
            raise AssertionError(r)
    elif not r["committed"] == r["taken"] == r["accepted"] == n:
        raise AssertionError(r)
    if "JOURNAL_MODE wal" not in output or "SYNCHRONOUS 2" not in output:
        raise AssertionError("Missing durability settings")
    batches = {}
    receipts = {}
    for line in output.splitlines():
        if line.startswith("BATCH "):
            _, batch, count, reason, us = line.split()
            batch, count, us = map(int,(batch,count,us))
            if batch in batches or not 0 < count <= chunk or us < 0:
                raise AssertionError(line)
            if reason not in ("full","deadline","drain") or (reason == "full") != (count == chunk):
                raise AssertionError(line)
            if reason == "deadline" and flush == 0:
                raise AssertionError(line)
            if reason == "drain" and (fault or batch != r["transactions"]):
                raise AssertionError(line)
            batches[batch] = (count, reason, us)
        elif line.startswith("RECEIPT "):
            _, seq, batch, latency = line.split()
            seq, batch, latency = map(int,(seq,batch,latency))
            if seq in receipts or not 1 <= seq <= n or not 0 <= latency <= r["elapsed_us"]:
                raise AssertionError(line)
            receipts[seq] = (batch,latency)
    if set(batches) != set(range(1,r["transactions"]+1)) or len(receipts) != r["committed"]:
        raise AssertionError("Missing batches/receipts")
    counts = Counter(batch for batch,_ in receipts.values())
    if counts != {b: v[0] for b,v in batches.items()}:
        raise AssertionError("Batch accounting")
    if sum(v[2] for v in batches.values()) > r["elapsed_us"]:
        raise AssertionError("Commit time accounting")
    for batch,latency in receipts.values():
        if latency < batches[batch][2]:
            raise AssertionError("Receipt before commit duration")
    with closing(sqlite3.connect(db.resolve().as_uri()+"?mode=ro",uri=True)) as c:
        if c.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise AssertionError("integrity")
        if c.execute("PRAGMA journal_mode").fetchone() != ("wal",):
            raise AssertionError("journal")
        if not any(x[1]=="UX_Writer_SeqNo" and x[2]==1 for x in c.execute("PRAGMA index_list('WriterRow')")):
            raise AssertionError("unique index")
        persisted=set()
        for seq,sensor,amount in c.execute("SELECT SeqNo,Sensor,Amount FROM WriterRow ORDER BY SeqNo"):
            if seq in persisted or seq not in receipts or sensor!=(seq-1)%128 or amount!=(seq-1)%20001-10000:
                raise AssertionError((seq,sensor,amount))
            persisted.add(seq)
        if persisted != set(receipts):
            raise AssertionError("Receipt set differs from DB")
    latencies=sorted(v[1] for v in receipts.values())
    reasons=Counter(v[1] for v in batches.values())
    r.update(rows_per_s=r["committed"]*1e6/r["elapsed_us"],
             latency_p50_us=percentile(latencies,.5),latency_p95_us=percentile(latencies,.95),
             latency_p99_us=percentile(latencies,.99),latency_max_us=latencies[-1],
             full_batches=reasons["full"],deadline_batches=reasons["deadline"],drain_batches=reasons["drain"],
             mean_batch_rows=r["committed"]/r["transactions"],
             commit_us=sum(v[2] for v in batches.values()),max_commit_us=max(v[2] for v in batches.values()),verified=True)
    return r


class Lab23c2Tests(unittest.TestCase):
    def checked(self,n,workers,capacity,chunk,flush,pace,queue,fault=False):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.db"
            heap=Path(tmp)/"heap.log"
            args=[str(BIN),str(db),*map(str,(n,workers,capacity,chunk,flush,pace)),queue]
            if fault: args.append("rollback")
            p=subprocess.run(args,capture_output=True,text=True,env=heaptrc_environment(heap),timeout=60)
            report=read_heaptrc(heap)
            self.assertEqual(p.returncode,3 if fault else 0,p.stdout[-4000:]+p.stderr+report)
            self.assertTrue(heaptrc_report_clean(report),report)
            return verify(db,p.stdout,n,workers,capacity,chunk,flush,pace,queue,fault)

    def test_bounded_equivalence_and_drain(self):
        for queue in ("ring","native"):
            for capacity in (1,17,128):
                with self.subTest(queue=queue,capacity=capacity):
                    r=self.checked(257,4,capacity,37,0,0,queue)
                    self.assertEqual(r["full_batches"],6)
                    self.assertEqual(r["drain_batches"],1)

    def test_expired_deadline_drains_available_backlog(self):
        for queue in ("ring","native"):
            with self.subTest(queue=queue), tempfile.TemporaryDirectory() as tmp:
                heap=Path(tmp)/"heap.log"
                p=subprocess.run([str(BIN),"probe-expired",queue],capture_output=True,text=True,
                                 env=heaptrc_environment(heap),timeout=10)
                report=read_heaptrc(heap)
                self.assertEqual(p.returncode,0,p.stdout+p.stderr+report)
                self.assertIn("PASS expired backlog "+queue,p.stdout)
                self.assertTrue(heaptrc_report_clean(report),report)

    def test_paced_deadline_flush(self):
        for queue in ("ring","native"):
            with self.subTest(queue=queue):
                r=self.checked(12,1,4,32,5,30,queue)
                self.assertGreater(r["deadline_batches"],0)
                self.assertEqual(r["full_batches"],0)

    def test_rollback_receipts_match_persisted(self):
        for queue in ("ring","native"):
            with self.subTest(queue=queue):
                self.checked(257,4,17,37,0,0,queue,True)

    def test_refuse_existing_db(self):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.db"; heap=Path(tmp)/"heap.log"
            db.write_bytes(b"keep")
            p=subprocess.run([str(BIN),str(db),"12","1","4","32","5","30","native"],capture_output=True,text=True,
                             env=heaptrc_environment(heap),timeout=30)
            self.assertEqual(p.returncode,1,p.stdout+p.stderr)
            self.assertEqual(db.read_bytes(),b"keep")
            self.assertTrue(heaptrc_report_clean(read_heaptrc(heap)))
