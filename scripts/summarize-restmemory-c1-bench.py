#!/usr/bin/env python3
"""Aggregate native measurements; no replacement for native correctness oracles."""
import csv
import re
import statistics
import sys
from pathlib import Path

root = Path(sys.argv[1])
pattern = re.compile(r'^FLUSH_BENCH rows=(\d+) sparse_rows=(\d+) insert_us=(\d+) sparse_us=(\d+) dense_us=(\d+) idle100_us=(\d+)$', re.M)
memory = re.compile(r'^BENCH_MEMORY after_idle VmHWM:\s+(\d+)\s+kB$', re.M)
metrics = ('insert_us', 'sparse_us', 'dense_us', 'idle100_us', 'peak_rss_kib')
samples = {}
with (root/'samples.tsv').open('w', newline='') as f:
    w = csv.writer(f, delimiter='\t', lineterminator='\n')
    w.writerow(('variant','rows','rep','sparse_rows',*metrics))
    for n in (1000,10000,100000):
        for rep in range(6):
            for variant in ('ab','abc1'):
                data = (root/variant/str(n)/str(rep)/'test.log').read_text()
                m = pattern.findall(data)
                h = memory.findall(data)
                if len(m)!=1 or len(h)!=1:
                    raise SystemExit(f'Invalid measurement: {variant}/{n}/{rep}')
                rows,k,*times = map(int,m[0])
                if rows!=n or k!=n//100 or min(times)<=0 or int(h[0])<=0:
                    raise SystemExit(f'Invalid result: {variant}/{n}/{rep}')
                values = times+[int(h[0])]
                w.writerow((variant,n,rep,k,*values))
                if rep:
                    samples[n,variant,rep] = values
with (root/'summary.tsv').open('w', newline='') as f:
    w = csv.writer(f, delimiter='\t', lineterminator='\n')
    w.writerow(('rows','metric','ab_median','abc1_median','paired_median_change_pct','ab_min','ab_max','abc1_min','abc1_max'))
    for n in (1000,10000,100000):
        for i,metric in enumerate(metrics):
            a = [samples[n,'ab',r][i] for r in range(1,6)]
            b = [samples[n,'abc1',r][i] for r in range(1,6)]
            change = statistics.median(100*(y/x-1) for x,y in zip(a,b))
            w.writerow((n,metric,statistics.median(a),statistics.median(b),f'{change:.2f}',min(a),max(a),min(b),max(b)))
print((root/'summary.tsv').read_text(),end='')
