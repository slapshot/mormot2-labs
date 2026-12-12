#!/usr/bin/env python3
"""Patch D candidate: initialize modified in the non-unique EngineUpdate branch."""
from pathlib import Path
import sys
p = Path(sys.argv[1])
raw = p.read_bytes()
nl = b'\r\n' if b'\r\n' in raw else b'\n'
s = raw.decode('utf-8').replace('\r\n','\n')
start = s.index('function TRestStorageInMemory.EngineUpdate(')
stop = s.index('function TRestStorageInMemory.UpdateOne(Rec:',start)
body = s[start:stop]
old = '      fValue[i].FillFrom(SentData);'
new = '      fValue[i].FillFrom(SentData, @modified);'
for anchor in ('modified: TFieldBits;', 'rec.FillFrom(SentData, @modified);',
               'InternalTrackChangeUpdated(fValue[i], modified);', old):
    if body.count(anchor) != 1:
        raise SystemExit('Patch D anchor mismatch: '+anchor)
p.write_bytes((s[:start]+body.replace(old,new,1)+s[stop:]).encode('utf-8').replace(b'\n',nl))
