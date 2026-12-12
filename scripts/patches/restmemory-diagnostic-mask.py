#!/usr/bin/env python3
"""Independent diagnostic variants of the pinned InternalTrackChangeUpdated."""
from pathlib import Path
import sys
p = Path(sys.argv[1])
variant = sys.argv[2]
raw = p.read_bytes()
nl = b'\r\n' if b'\r\n' in raw else b'\n'
s = raw.decode('utf-8').replace('\r\n','\n')
if variant == 'union':
    old = '''  {$if SizeOf(TFieldBits) = 8}
  PInt64(b)^ := PInt64(b)^ or PInt64(@Fields)^;
  {$else}
  b^ := b^ + Fields;
  {$ifend}'''
    new = '  b^ := b^ + Fields;'
    start = s.index('procedure TRestStorageInMemory.InternalTrackChangeUpdated(')
    stop = s.index('function TRestStorageInMemory.IDToIndex(', start)
elif variant == 'noinline':
    old = '''    procedure InternalTrackChangeUpdated(aRec: TOrm; const Fields: TFieldBits);
      {$ifdef HASINLINE}inline;{$endif}'''
    new = '    procedure InternalTrackChangeUpdated(aRec: TOrm; const Fields: TFieldBits);'
    start = 0
    stop = s.index('procedure TRestStorageInMemory.InternalTrackChangeUpdated(')
else:
    raise SystemExit('Unknown diagnostic variant')
if s[start:stop].count(old) != 1 or s.count(old) != 1:
    raise SystemExit('Patch anchor mismatch')
s = s[:start] + s[start:stop].replace(old,new,1) + s[stop:]
p.write_bytes(s.encode('utf-8').replace(b'\n',nl))
