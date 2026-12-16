#!/usr/bin/env python3
"""C5-01 exploratory paired analysis; correctness and mode evidence required."""
import csv
import importlib.util
import re
import statistics as S
import sys
from pathlib import Path

VARIANTS=('baseline','disabled','indexed')
ORDERS=('baseline disabled indexed','baseline indexed disabled','disabled baseline indexed',
        'disabled indexed baseline','indexed baseline disabled','indexed disabled baseline')
FIXED=('idle100_us','fixed_mutation_us','fixed_flush_us','mixed_update_us','mixed_add_us',
       'mixed_delete_us','mixed_flush_us','mixed_total_us')
def records(lines,prefix,a):
    return [a.fields(l) for l in lines if l.startswith(prefix+' ')]
def main(root):
    spec=importlib.util.spec_from_file_location('c4b',root/'selection.py')
    a=importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
    with (root/'execution-order.tsv').open(newline='') as f:
        blocks=list(csv.DictReader(f,delimiter='\t'))
    sizes=sorted({int(b['rows']) for b in blocks})
    assert sizes in ([10000,100000],[1000000]),sizes
    observations=[]; rss=[]; states=[]; contrasts=[]; summary=[]
    for n in sizes:
        group=[b for b in blocks if int(b['rows'])==n]
        assert len(group)==7
        for rep,b in enumerate(group):
            seed=202612+rep; slot=max(0,rep-1); order=ORDERS[slot]
            assert (int(b['rep']),int(b['seed']),int(b['slot']),b['warmup'],b['order'])==(rep,seed,slot,'1' if rep==0 else '0',order)
            expected={s:a.selection(n,seed,s) for s in range(12)}
            for v in VARIANTS:
                folder=root/'bench'/str(n)/str(rep)/v
                lines=(folder/'realistic'/'test.log').read_text().splitlines()
                assert lines.count('SQLITE_SOURCE_ID '+a.SQLID)==1
                assert lines.count('REALISTIC_ORACLE PASS scenarios=12')==1
                rows=records(lines,'REALISTIC_BENCH',a); mode=records(lines,'C5_STATE',a)
                mem=[int(m.group(1)) for l in lines if (m:=re.fullmatch(r'REALISTIC_MEMORY VmHWM:\s+(\d+)\s+kB',l))]
                assert len(rows)==12 and len(mode)==24 and len(mem)==1 and mem[0]>0
                enabled=int(v=='indexed')
                if rep:
                    rss.append(dict(rows=n,rep=rep,variant=v,peak_rss_kib=mem[0]))
                for step,r in enumerate(rows):
                    scenario=(step+slot)%12; k,digest,first=expected[scenario]
                    d=a.DENSITY[scenario%4]; pattern=a.PATTERNS[scenario//4]
                    assert (int(r['rows']),int(r['seed']),int(r['slot']),int(r['step']))==(n,seed,slot,step)
                    assert (r['pattern'],int(r['density_permille']),int(r['dirty']),int(r['digest']))==(pattern,d,k,digest)
                    before,after=mode[step*2:step*2+2]
                    assert before['phase']=='realistic-before' and after['phase']=='realistic-after'
                    assert int(before['enabled'])==int(after['enabled'])==enabled
                    assert int(after['pending'])==int(after['scan'])==0
                    if enabled:
                        if d==500:
                            assert int(before['scan'])==1 and int(before['pending'])>0
                        else:
                            assert int(before['scan'])==0 and int(before['pending'])==k
                    else:
                        assert int(before['scan'])==int(before['pending'])==0
                    if rep:
                        states.append(dict(rows=n,rep=rep,variant=v,workload=f'{pattern}/{d}',**before))
                    mutation=int(r['mutation_us']); flush=int(r['flush_us'])
                    assert mutation>=0 and flush>=0
                    if rep:
                        for metric,value in [('mutation_us',mutation),('flush_us',flush),('mutation_plus_flush_us',mutation+flush)]:
                            observations.append(dict(rows=n,rep=rep,variant=v,workload=f'{pattern}/{d}',metric=metric,elapsed_us=value))
                lines=(folder/'fixed'/'test.log').read_text().splitlines()
                assert lines.count('SQLITE_SOURCE_ID '+a.SQLID)==1 and lines.count('C5_FIXED_ORACLE PASS')==1
                f=records(lines,'C5_FIXED_BENCH',a); mode=records(lines,'C5_STATE',a)
                assert len(f)==1 and len(mode)==4
                f=f[0]
                assert (int(f['rows']),int(f['fixed_dirty']),int(f['churn']))==(n,100,16)
                for state,phase in zip(mode,('idle-before','fixed-before','fixed-after','mixed-after')):
                    assert state['phase']==phase and int(state['enabled'])==enabled and int(state['scan'])==0
                    assert int(state['pending'])==(100 if phase=='fixed-before' and enabled else 0)
                    if rep:
                        states.append(dict(rows=n,rep=rep,variant=v,workload='fixed-mixed',**state))
                assert int(f['mixed_total_us'])>=sum(int(f[x]) for x in ('mixed_update_us','mixed_add_us','mixed_delete_us','mixed_flush_us'))
                for metric in FIXED:
                    value=int(f[metric]); assert value>=0
                    if rep:
                        observations.append(dict(rows=n,rep=rep,variant=v,workload='fixed-mixed',metric=metric,elapsed_us=value))
        keys=sorted({(r['workload'],r['metric']) for r in observations if r['rows']==n})
        assert len(keys)==44
        for workload,metric in keys:
            g={(r['rep'],r['variant']):r['elapsed_us'] for r in observations if r['rows']==n and r['workload']==workload and r['metric']==metric}
            assert len(g)==18
            for base,v in [('baseline','disabled'),('baseline','indexed'),('disabled','indexed')]:
                values=[]
                for rep in range(1,7):
                    c,p=g[rep,base],g[rep,v]
                    delta=100*(p/c-1) if c else None
                    if delta is not None: values.append(delta)
                    contrasts.append(dict(rows=n,workload=workload,metric=metric,rep=rep,base=base,variant=v,base_us=c,variant_us=p,delta_pct='' if delta is None else delta))
                row=dict(rows=n,workload=workload,metric=metric,base=base,variant=v,pairs=len(values),
                    baseline_median_us=S.median(g[i,base] for i in range(1,7)),
                    variant_median_us=S.median(g[i,v] for i in range(1,7)),
                    median_pct=S.median(values) if values else '',
                    q1_pct=a.quantile(values,.25) if values else '',
                    q3_pct=a.quantile(values,.75) if values else '',
                    faster=sum(x<0 for x in values),slower=sum(x>0 for x in values))
                summary.append(row)
                if base=='baseline' and v=='indexed':
                    print('C5_DELTA',n,workload,metric,'median_pct='+str(row['median_pct']),
                          'baseline_us='+str(row['baseline_median_us']),'indexed_us='+str(row['variant_median_us']))
    assert len(observations)==len(sizes)*18*44
    assert len(contrasts)==len(sizes)*6*44*3
    for name,data in [('observations',observations),('paired-deltas',contrasts),('summary',summary),('peak-rss',rss),('index-states',states)]:
        a.tsv(root/(name+'.tsv'),data)
    print('C5_DATA_PASS',len(observations),'observations',len(contrasts),'matched contrasts; exploratory, not final qualification')

if __name__=='__main__':
    main(Path(sys.argv[1]))
