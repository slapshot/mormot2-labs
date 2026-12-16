#!/usr/bin/env python3
"""C5-02 selection replay helpers, derived from C4-04B."""
import csv
import re
import statistics as S
import sys
from pathlib import Path

VARIANTS=('official','c4_01','c4_02b')
ORDERS=('official c4_01 c4_02b','official c4_02b c4_01','c4_01 official c4_02b',
        'c4_01 c4_02b official','c4_02b official c4_01','c4_02b c4_01 official')
DENSITY=(1,10,25,50,100,500)
PATTERNS=('random','clustered','alternating')
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'

def selection(n,seed,scenario):
    k=n//1000*DENSITY[scenario%6]
    state=seed*16+scenario+1
    def next_index(bound):
        nonlocal state
        state=(state*1664525+1013904223)&0xffffffff
        return state%bound
    kind=scenario//6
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

