#!/usr/bin/env python3
"""Paired profile overhead and phase attribution; no third-party packages."""
import csv
import random
import statistics as S
import sys
from pathlib import Path

SIZES = (1000, 10000, 100000)
METRICS = dict(insert='insert_us', dense='dense_us', **{
    'sparse-head':'sparse_us', 'sparse-tail':'sparse_tail_us',
    'single-first':'first_dirty_us', 'single-middle':'middle_dirty_us',
    'single-last':'last_dirty_us', 'idle100':'idle100_us'})
PHASES = ('other admission_wait admission_hold capture_wait discovery batch_setup '
          'delete add update finalize publish clear capture_unlock wire_copy send '
          'validate cleanup complete_wait complete_hold done').split()
CAPTURE = PHASES[4:13]
SCAN = ['discovery','add','update','clear']
SQLID = '2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'

def fields(line):
    items = [p.split('=',1) for p in line.split()[1:]]
    out = dict(items)
    assert len(out) == len(items), line
    return out

def one(lines, prefix):
    found = [fields(l) for l in lines if l.startswith(prefix+' ')]
    assert len(found) == 1, (prefix, len(found))
    return found[0]

def read_run(path, n, slot, variant):
    lines = path.read_text().splitlines()
    assert lines.count('SQLITE_SOURCE_ID '+SQLID) == 1, path
    a, b = (one(lines,p) for p in ('FLUSH_BENCH','FLUSH_POSITION_BENCH'))
    assert int(a['rows']) == int(b['rows']) == n and int(a['sparse_rows']) == n//100
    assert int(one(lines,'FLUSH_ORDER')['order']) == slot, path
    t = {w:int((a|b)[k]) for w,k in METRICS.items()}
    assert min(t.values()) > 0, path
    profiles = [fields(l) for l in lines if l.startswith('RESTMEMORY_PROFILE ')]
    if variant == 'clean':
        assert not profiles, path
        return t, []
    clock = one(lines,'PROFILE_CLOCK')
    assert int(clock['pairs']) == 10000 and int(clock['elapsed_us']) > 0
    assert len(profiles) == 8 and {r['workload'] for r in profiles} == (set(t)-{'idle100'}|{'idle-last'}), path
    result = []
    for r in profiles:
        w = r.pop('workload'); p = {k:int(v) for k,v in r.items()}
        assert p['rows'] == n and p['total_us'] >= 0
        assert all(p[k+'_us'] >= 0 for k in PHASES)
        assert sum(p[k+'_us'] for k in PHASES) == p['total_us'], path
        assert p['external_us'] == (-1 if w == 'idle-last' else t[w]), path
        assert p['expected_resize_us'] >= 0 and p['expected_resize_calls'] >= 0
        result.append(dict(workload=w, **p))
    return t, result

def quantile(values, q):
    v = sorted(values); x = (len(v)-1)*q; i = int(x)
    return v[i]+(v[min(i+1,len(v)-1)]-v[i])*(x-i)

def bootstrap(values):
    # Resample whole matched blocks, stratified by position slot and first variant.
    rng = random.Random(20261216)
    groups = list(values.values())
    draws = [S.median([rng.choice(g) for g in groups for _ in g]) for _ in range(5000)]
    return quantile(draws,.025), quantile(draws,.975)

def tsv(path, rows):
    with path.open('w',newline='') as f:
        w=csv.DictWriter(f, fieldnames=list(rows[0]), delimiter='\t'); w.writeheader(); w.writerows(rows)

def main(root):
    with (root/'execution-order.tsv').open(newline='') as f:
        order=list(csv.DictReader(f,delimiter='\t'))
    assert len(order)==78
    samples=[]; pairs=[]; phases=[]; verdicts=[]
    for n in SIZES:
        block=[r for r in order if int(r['rows'])==n]
        assert [int(r['rep']) for r in block]==list(range(26))
        assert [r['warmup'] for r in block]==['1']*2+['0']*24
        for r in block:
            rep=int(r['rep']); slot=int(r['slot']); first=r['first']
            assert first in ('clean','profile') and 0<=slot<=5
            vals={}
            for v in ('clean','profile'):
                vals[v], p=read_run(root/'bench'/str(n)/str(rep)/v/'test.log',n,slot,v)
                if rep>=2:
                    samples.extend(dict(rep=rep,slot=slot,first=first,**x) for x in p)
            if rep>=2:
                for w in METRICS:
                    c=vals['clean'][w]; p=vals['profile'][w]
                    pairs.append(dict(rows=n,rep=rep,slot=slot,first=first,workload=w,clean_us=c,profile_us=p,delta_pct=100*(p/c-1)))
        for w in METRICS:
            g=[r for r in pairs if r['rows']==n and r['workload']==w]
            strata={(s,v):[r['delta_pct'] for r in g if r['slot']==s and r['first']==v] for s in range(6) for v in ('clean','profile')}
            assert all(len(x)==2 for x in strata.values())
            d=[r['delta_pct'] for r in g]; med=S.median(d); lo,hi=bootstrap(strata)
            verdict='OUTSIDE_BUDGET' if abs(med)>5 else ('WITHIN_BUDGET' if lo>=-5 and hi<=5 else 'INCONCLUSIVE')
            verdicts.append(dict(rows=n,workload=w,pairs=len(g),median_pct=med,q1_pct=quantile(d,.25),q3_pct=quantile(d,.75),ci_low=lo,ci_high=hi,clean_first_pct=S.median(r['delta_pct'] for r in g if r['first']=='clean'),profile_first_pct=S.median(r['delta_pct'] for r in g if r['first']=='profile'),verdict=verdict))
        for w in set(METRICS)-{'idle100'}|{'idle-last'}:
            g=[r for r in samples if r['rows']==n and r['workload']==w]; assert len(g)==24
            # Share computed per call, then median; no division by a rounded zero.
            valid=[r for r in g if r['total_us']>0]
            phases.append(dict(rows=n,workload=w,samples=len(g),nonzero_total=len(valid),median_total_us=S.median(r['total_us'] for r in g),scan_encode_share_pct=S.median(100*sum(r[k+'_us'] for k in SCAN)/r['total_us'] for r in valid) if valid else '',capture_hold_est_us=S.median(sum(r[k+'_us'] for k in CAPTURE) for r in g),**{k+'_median_us':S.median(r[k+'_us'] for r in g) for k in PHASES+['expected_resize']}))
    assert len(samples)==len(pairs)==576 and len(verdicts)==len(phases)==24
    for name,data in [('phase-samples',samples),('paired-overhead',pairs),('overhead-summary',verdicts),('phase-summary',sorted(phases,key=lambda r:(r['rows'],r['workload'])))]: tsv(root/(name+'.tsv'),data)
    for r in verdicts:
        print('OVERHEAD',r['rows'],r['workload'],f"median={r['median_pct']:+.2f}% CI=[{r['ci_low']:+.2f},{r['ci_high']:+.2f}]",r['verdict'])
    for r in sorted(phases,key=lambda r:(r['rows'],r['workload'])):
        if r['rows']==100000: print('PHASE_100K',r['workload'],f"total={r['median_total_us']}us scan_encode_share={r['scan_encode_share_pct']}% capture_hold_est={r['capture_hold_est_us']}us")
    result='QUALIFIED' if all(r['verdict']=='WITHIN_BUDGET' for r in verdicts) else 'NOT_QUALIFIED'
    (root/'profile-verdict.txt').write_text(result+'\n')
    print('PROFILE_OVERHEAD',result)

if __name__=='__main__':
    main(Path(sys.argv[1]))
