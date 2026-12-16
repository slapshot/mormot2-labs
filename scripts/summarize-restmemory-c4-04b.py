#!/usr/bin/env python3
"""C4-04B: independent selection replay, raw log validation and matched contrasts."""
import csv
import re
import statistics as S
import sys
from pathlib import Path

VARIANTS=('official','c4_01','c4_02b')
ORDERS=('official c4_01 c4_02b','official c4_02b c4_01','c4_01 official c4_02b',
        'c4_01 c4_02b official','c4_02b official c4_01','c4_02b c4_01 official')
DENSITY=(1,10,100,500)
PATTERNS=('random','clustered','alternating')
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'

def selection(n,seed,scenario):
    k=n//1000*DENSITY[scenario%4]
    state=seed*16+scenario+1
    def next_index(bound):
        nonlocal state
        state=(state*1664525+1013904223)&0xffffffff
        return state%bound
    kind=scenario//4
    if kind==0:
        pool=list(range(1,n+1))
        ids=[]
        for i in range(k):
            j=i+next_index(n-i)
            pool[i],pool[j]=pool[j],pool[i]
            ids.append(pool[i])
    elif kind==1:
        ids=[]
        for q in range(4):
            c=k//4+(q<k%4)
            if c:
                start=q*(n//4)+1+next_index(n//4-c+1)
                ids.extend(range(start,start+c))
    else:
        start=next_index(n)
        ids=[(start+i*(n//k))%n+1 for i in range(k)]
    assert len(ids)==len(set(ids))==k
    assert min(ids)>=1 and max(ids)<=n
    digest=0
    for i in ids:
        digest=(digest*65599+i)&0xffffffff
    return k,digest,min(ids)

def fields(line):
    parts=[s.split('=',1) for s in line.split()[1:]]
    d=dict(parts)
    assert len(d)==len(parts),line
    return d

def tsv(path,rows):
    assert rows
    with path.open('w',newline='') as f:
        w=csv.DictWriter(f,fieldnames=list(rows[0]),delimiter='\t')
        w.writeheader(); w.writerows(rows)

def quantile(values,q):
    a=sorted(values); i=(len(a)-1)*q; lo=int(i)
    return a[lo]+(a[min(lo+1,len(a)-1)]-a[lo])*(i-lo)

def main(root):
    with (root/'execution-order.tsv').open(newline='') as f:
        blocks=list(csv.DictReader(f,delimiter='\t'))
    sizes=sorted({int(b['rows']) for b in blocks})
    assert sizes in ([10000,100000],[1000000]),sizes
    samples=[]; pairs=[]; summary=[]; memory=[]
    for n in sizes:
        measured=6 if n==1000000 else 12
        group=[b for b in blocks if int(b['rows'])==n]
        assert len(group)==measured+1
        for rep,b in enumerate(group):
            seed=202612+rep; slot=0 if rep==0 else rep-1
            order=ORDERS[0 if rep==0 else (rep-1)%6]
            assert (int(b['rep']),int(b['seed']),int(b['slot']),b['warmup'],b['order'])==(rep,seed,slot,'1' if rep==0 else '0',order)
            expected={s:selection(n,seed,s) for s in range(12)}
            for v in VARIANTS:
                path=root/'bench'/str(n)/str(rep)/v/'test.log'
                lines=path.read_text().splitlines()
                assert lines.count('SQLITE_SOURCE_ID '+SQLID)==1,path
                assert lines.count('REALISTIC_ORACLE PASS scenarios=12')==1,path
                raw=[fields(l) for l in lines if l.startswith('REALISTIC_BENCH ')]
                rss=[int(m.group(1)) for l in lines if (m:=re.fullmatch(r'REALISTIC_MEMORY VmHWM:\s+(\d+)\s+kB',l))]
                assert len(raw)==12 and len(rss)==1 and rss[0]>0,path
                if rep:
                    memory.append(dict(rows=n,rep=rep,variant=v,peak_rss_kib=rss[0]))
                for step,r in enumerate(raw):
                    scenario=(step+slot)%12
                    k,digest,first=expected[scenario]
                    assert (int(r['rows']),int(r['seed']),int(r['slot']),int(r['step']))==(n,seed,slot,step),path
                    assert (r['pattern'],int(r['density_permille']),int(r['dirty']),int(r['digest']))==(PATTERNS[scenario//4],DENSITY[scenario%4],k,digest),path
                    assert int(r['flush_us'])>0 and int(r['mutation_us'])>=0,path
                    if rep:
                        samples.append(dict(rep=rep,variant=v,position=order.split().index(v),first_dirty_id=first,
                            c4_02b_theoretical_visits=3*n-2*(first-1)+1,**r))
        for pattern in PATTERNS:
            for d in DENSITY:
                g=[r for r in samples if int(r['rows'])==n and r['pattern']==pattern and int(r['density_permille'])==d]
                assert len(g)==measured*3
                by={(r['rep'],r['variant']):r for r in g}
                for metric in ('flush_us','mutation_us'):
                    for base,v in [('official','c4_01'),('official','c4_02b'),('c4_01','c4_02b')]:
                        values=[]
                        for rep in range(1,measured+1):
                            a=int(by[rep,base][metric]); b=int(by[rep,v][metric])
                            assert a>0
                            delta=100*(b/a-1)
                            values.append(delta)
                            pairs.append(dict(rows=n,pattern=pattern,density_permille=d,metric=metric,rep=rep,base=base,variant=v,base_us=a,variant_us=b,delta_pct=delta))
                        row=dict(rows=n,pattern=pattern,density_permille=d,metric=metric,base=base,variant=v,pairs=measured,
                            median_pct=S.median(values),q1_pct=quantile(values,.25),q3_pct=quantile(values,.75),
                            faster=sum(x<0 for x in values),slower=sum(x>0 for x in values))
                        summary.append(row)
                        if metric=='flush_us' and v=='c4_02b':
                            print('REALISTIC_DELTA',n,pattern,d,base,'->',v,
                                  f"median={row['median_pct']:+.2f}% IQR=[{row['q1_pct']:+.2f},{row['q3_pct']:+.2f}]")
    tsv(root/'samples.tsv',samples); tsv(root/'paired-deltas.tsv',pairs)
    tsv(root/'summary.tsv',summary); tsv(root/'peak-rss.tsv',memory)
    print('REALISTIC_DATA_PASS',len(samples),'measured workload observations',len(pairs),'paired contrasts')

if __name__=='__main__':
    main(Path(sys.argv[1]))
