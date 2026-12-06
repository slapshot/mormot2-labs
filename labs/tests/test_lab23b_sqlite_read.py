"""Oracle indipendente: formula fixture, query, digest ordinato, piani osservati."""
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

BIN = binary_path("23b-sqlite-read")
INDEXES = ("base", "sensor", "compound", "covering")
QUERIES = ("point", "range", "projection", "group", "offset", "keyset")
MODES = [(q, m) for q in QUERIES for m in ("raw", "table", "object")
         if m != "object" or q in ("point", "range")]


def fixture(i):
    return (i, i, (i-1)%128, (i-1)%20001-10000, ("camera", "caffè", "l'ospite", "")[(i-1)%4])


def digest(rows):
    h = n = 0
    for row in rows:
        n += 1
        for value in row:
            values = [value] if isinstance(value, int) else [len(value.encode("utf-8")), *value.encode("utf-8")]
            for v in values:
                h = (h*131+v) % 1000000007
    return n, h


def oracle(n):
    group = [[0, 0] for _ in range(128)]
    selected = []
    for i in range(1, n+1):
        row = fixture(i)
        group[row[2]][0] += 1
        group[row[2]][1] += row[3]
        if n//4 <= i <= n*3//4 and row[2] == 17:
            selected.append(row)
    page = [fixture(i) for i in range(n//2+1, min(n, n//2+64)+1)]
    return {"point": digest([fixture(n//2)]), "range": digest(selected),
            "projection": digest((r[0],r[3]) for r in selected),
            "group": digest((i,*v) for i,v in enumerate(group)),
            "offset": digest(page), "keyset": digest(page)}


def verify(path, output, n, reps, index, result_cache):
    if [l for l in output.splitlines() if l.startswith('RESULT_CACHE ')] != ['RESULT_CACHE '+str(int(result_cache == 'on'))]:
        raise AssertionError('Result cache mode mismatch')
    probes = [line for line in output.splitlines() if line.startswith('UTF8_PROBE ')]
    expected_hex = ['63616D657261', '63616666C3A8', '6C276F7370697465', '']
    if len(probes) != 4 or any(not line.startswith(f'UTF8_PROBE {i} ') or line.split(' hex=', 1)[-1] != value
                               for i, (line, value) in enumerate(zip(probes, expected_hex), 1)):
        raise AssertionError(f'UTF8 property probe mismatch: {probes}')
    expected = oracle(n)
    results = []
    keys = set()
    plans = {q: [] for q in QUERIES}
    for line in output.splitlines():
        if line.startswith("PLAN "):
            _, q, plan = line.split(" ",2)
            plans[q].append(plan)
        if line.startswith("RESULT "):
            _, q, m, rnd, loops, rows, checksum, us = line.split()
            rnd, loops, rows, checksum, us = map(int,(rnd,loops,rows,checksum,us))
            key = (q,m,rnd)
            if key in keys or (q,m) not in MODES or not 1<=rnd<=reps:
                raise AssertionError(f"Unexpected result {key}")
            keys.add(key)
            if (rows,checksum)!=expected[q] or loops<=0 or us<=0:
                raise AssertionError(f"Oracle mismatch: {line}, expected {expected[q]}")
            results.append(dict(query=q,mode=m,round=rnd,loops=loops,rows=rows,digest=checksum,elapsed_us=us,us_per_query=us/loops))
    if len(keys)!=len(MODES)*reps or not all(plans.values()):
        raise AssertionError("Missing results or plans")
    with closing(sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True)) as db:
        if db.execute("PRAGMA integrity_check").fetchall()!=[("ok",)]:
            raise AssertionError("integrity_check failed")
        names={r[1] for r in db.execute("PRAGMA index_list('Lab23ReadRow')")}
        additional={"base":set(),"sensor":{"IX_Read_Sensor"},"compound":{"IX_Read_SensorSeq"},"covering":{"IX_Read_Cover"}}[index]
        if names!={"UX_Read_SeqNo"}|additional:
            raise AssertionError(f"Unexpected index set {names}")
        cursor=db.execute("SELECT ID,SeqNo,Sensor,Amount,LabelText FROM Lab23ReadRow ORDER BY ID")
        for i in range(1,n+1):
            if cursor.fetchone()!=fixture(i):
                raise AssertionError(f"Fixture mismatch {i}")
        if cursor.fetchone() is not None:
            raise AssertionError("Extra fixture rows")
    return results, plans


class Lab23bTests(unittest.TestCase):
    def test_equivalence_and_plans(self):
        for index in INDEXES:
            with self.subTest(index=index), tempfile.TemporaryDirectory() as tmp:
                p=Path(tmp)/"fixture.db"
                heap=Path(tmp)/"heap.log"
                run=subprocess.run([str(BIN),str(p),"1024",index,"1","off"],capture_output=True,text=True,
                                   encoding="utf-8",env=heaptrc_environment(heap),timeout=60)
                report=read_heaptrc(heap)
                self.assertEqual(run.returncode,0,run.stdout+run.stderr+report)
                self.assertTrue(heaptrc_report_clean(report),report)
                verify(p,run.stdout,1024,1,index,"off")

    def test_existing_db_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"existing.db"
            p.write_bytes(b"keep")
            heap=Path(tmp)/"heap.log"
            run=subprocess.run([str(BIN),str(p),"1024","base","1","off"],capture_output=True,text=True,
                               env=heaptrc_environment(heap),timeout=30)
            self.assertEqual(run.returncode,1,run.stdout+run.stderr)
            self.assertEqual(p.read_bytes(),b"keep")
            self.assertTrue(heaptrc_report_clean(read_heaptrc(heap)))

    def test_result_cache_enabled(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"fixture.db"
            heap=Path(tmp)/"heap.log"
            run=subprocess.run([str(BIN),str(p),"1024","covering","1","on"],
                               capture_output=True,text=True,encoding="utf-8",
                               env=heaptrc_environment(heap),timeout=60)
            report=read_heaptrc(heap)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr+report)
            self.assertTrue(heaptrc_report_clean(report),report)
            verify(p,run.stdout,1024,1,"covering","on")
