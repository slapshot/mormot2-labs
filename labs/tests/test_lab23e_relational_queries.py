"""Oracolo indipendente: DTO esatti, fixture, indici, piani e numero chiamate."""
import sqlite3
import subprocess
import tempfile
import unittest
from collections import defaultdict
from contextlib import closing
from functools import lru_cache
from pathlib import Path
from external_support import binary_path, heaptrc_environment, heaptrc_report_clean, read_heaptrc

LAB="23e-relational-queries"
BIN=binary_path(LAB)
QUERIES=("detail","dashboard","zone","latest","nplusone")
MODES=("raw","table")
PROFILES=("base","compound","covering")
PLAN_NAMES=set(QUERIES)|{"nplusone-child"}

@lru_cache(maxsize=8)
def oracle(n):
    # Non esegue le query Pascal: calcola la semantica dal generatore.
    counts=[0]*64
    totals=[0]*64
    for i in range(1,n+1):
        d=(i-1)%60
        counts[d]+=1
        totals[d]+=(i-1)%20001-10000
    dashboard=[(d+1,d%4,counts[d],totals[d]) for d in range(64)]
    zone=[(z,sum(counts[z::4]),sum(totals[z::4]),sum(c>0 for c in counts[z::4])) for z in range(4)]
    detail=[(i,1+(i-1)%60,((i-1)%60)%4,(i-1)%20001-10000)
            for i in range(n//2+1,min(n,n//2+256)+1)]
    latest=[]
    for d in range(1,61):
        last=d+60*((n-d)//60)
        for rank in range(1,4):
            i=last-60*(rank-1)
            if i>=d:
                latest.append((d,i,(i-1)%20001-10000,rank))
    return dict(detail=detail,dashboard=dashboard,zone=zone,latest=latest,nplusone=dashboard)

def verify_db(path,n,profile):
    with closing(sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True)) as db:
        if db.execute("PRAGMA integrity_check").fetchall()!=[("ok",)]:
            raise AssertionError("integrity")
        if db.execute("PRAGMA journal_mode").fetchone()!=("wal",):
            raise AssertionError("journal mode")
        if db.execute("SELECT ID,Zone FROM JoinDevice ORDER BY ID").fetchall()!=[(i,(i-1)%4) for i in range(1,65)]:
            raise AssertionError("Parent fixture")
        actual,bad=db.execute("""SELECT count(*),coalesce(sum(CASE WHEN ID<1 OR ID>?
            OR Device IS NOT (1+(ID-1)%60) OR Amount IS NOT ((ID-1)%20001-10000)
            THEN 1 ELSE 0 END),0) FROM JoinObservation""",(n,)).fetchone()
        if (actual,bad)!=(n,0):
            raise AssertionError((actual,bad,n))
        if db.execute("SELECT count(*) FROM JoinObservation o LEFT JOIN JoinDevice d ON d.ID=o.Device WHERE d.ID IS NULL").fetchone()!=(0,):
            raise AssertionError("Orphan reference")
        expected={}
        if profile=="compound": expected={"IX_Join_DeviceID":[("Device",0),("ID",1)]}
        if profile=="covering": expected={"IX_Join_Cover":[("Device",0),("ID",1),("Amount",0)]}
        indexes={}
        for r in db.execute("PRAGMA index_list('JoinObservation')"):
            if r[2] or r[4]: raise AssertionError("Unexpected unique/partial index")
            indexes[r[1]]=[(i[2],i[3]) for i in db.execute("PRAGMA index_xinfo("+r[1]+")") if i[5]]
        if indexes!=expected or db.execute("PRAGMA index_list('JoinDevice')").fetchall():
            raise AssertionError((indexes,expected))
        return db.execute("PRAGMA page_count").fetchone()[0]*db.execute("PRAGMA page_size").fetchone()[0]

def verify(path,output,n,profile,reps):
    settings={}; options=[]; plans=defaultdict(list); results={}; rows=defaultdict(list); relation=[]
    names=("SQLITE_VERSION","SQLITE_SOURCE_ID","JOURNAL_MODE","SYNCHRONOUS","PAGE_SIZE","CACHE_SIZE","AUTOMATIC_INDEX","RESULT_CACHE")
    for line in output.splitlines():
        if line.startswith("RESULT "):
            _,q,m,rep,count,calls,elapsed=line.split()
            key=(q,m,int(rep))
            if key in results: raise AssertionError("Duplicate RESULT")
            results[key]=tuple(map(int,(count,calls,elapsed)))
        elif line.startswith("ROW "):
            _,q,m,rep,idx,*values=line.split()
            key=(q,m,int(rep))
            if len(values)!=4 or int(idx)!=len(rows[key]): raise AssertionError(line)
            rows[key].append(tuple(map(int,values)))
        elif line.startswith("PLAN "):
            _,q,plan=line.split(" ",2)
            plans[q].append(plan)
        elif line.startswith("COMPILE_OPTION "):
            options.append(line.split(" ",1)[1])
        elif line.startswith("RELATION "):
            relation.append(line)
        elif line.split(" ",1)[0] in names:
            k,v=line.split(" ",1)
            if k in settings: raise AssertionError("Duplicate setting")
            settings[k]=v
    if set(settings)!=set(names) or any(settings[k]!=v for k,v in
            dict(JOURNAL_MODE="wal",SYNCHRONOUS="2",RESULT_CACHE="0").items()):
        raise AssertionError(settings)
    if settings["AUTOMATIC_INDEX"] not in ("0","1") or not options or relation!=["RELATION 1 1 1 0"]:
        raise AssertionError("Missing runtime/typed relation evidence")
    if set(plans)!=PLAN_NAMES or any(not p or not all(p) for p in plans.values()):
        raise AssertionError("Missing plan")
    expected_keys={(q,m,r) for q in QUERIES for m in MODES for r in range(1,reps+1)}
    if set(results)!=expected_keys or set(rows)!=expected_keys:
        raise AssertionError("Missing or unexpected query cases")
    expected=oracle(n)
    db_bytes=verify_db(path,n,profile)
    records=[]
    for (q,m,rep),(count,calls,elapsed) in sorted(results.items()):
        if rows[q,m,rep]!=expected[q] or count!=len(expected[q]) or elapsed<=0 or calls!=(65 if q=="nplusone" else 1):
            raise AssertionError(f"DTO mismatch {q}/{m}/{rep}: {rows[q,m,rep][:3]} expected {expected[q][:3]}")
        records.append(dict(size=n,index=profile,query=q,mode=m,repetition=rep,rows=count,
                            sql_calls=calls,elapsed_us=elapsed,db_bytes=db_bytes,verified=True))
    return records,dict(settings=settings,compile_options=sorted(options)),dict(plans)

class Lab23eTests(unittest.TestCase):
    def check_fixture(self,n,profile):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.sqlite"; heap=Path(tmp)/"heap.log"
            p=subprocess.run([str(BIN),str(db),str(n),profile,"1"],capture_output=True,text=True,
                             env=heaptrc_environment(heap),timeout=60)
            report=read_heaptrc(heap)
            self.assertEqual(p.returncode,0,p.stdout[-4000:]+p.stderr+report)
            self.assertTrue(heaptrc_report_clean(report),report)
            records,_,_=verify(db,p.stdout,n,profile,1)
            self.assertEqual(len(records),10)
    def test_all_profiles_and_relational_projections(self):
        for profile in PROFILES:
            with self.subTest(profile=profile): self.check_fixture(1024,profile)
    def test_partial_cycle_and_left_join_empty_devices(self):
        self.check_fixture(257,"covering")
        self.assertEqual(oracle(257)["dashboard"][-1],(64,3,0,0))
    def test_refuse_existing_db(self):
        with tempfile.TemporaryDirectory() as tmp:
            db=Path(tmp)/"fixture.sqlite"; heap=Path(tmp)/"heap.log"; db.write_bytes(b"keep")
            p=subprocess.run([str(BIN),str(db),"1024","base","1"],capture_output=True,text=True,
                             env=heaptrc_environment(heap),timeout=30)
            self.assertEqual(p.returncode,1,p.stdout+p.stderr)
            self.assertEqual(db.read_bytes(),b"keep")
            self.assertTrue(heaptrc_report_clean(read_heaptrc(heap)))
