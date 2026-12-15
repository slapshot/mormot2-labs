#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$HOME/MyProjects/Dev-Projects"
LABS="${LABS:-$ROOT/labs/mormot2-labs}"
NAME=RESTMEMORY-C4-03-UNIFIED-20261215-195133-BwSnflK3
PIN=f4ed4ffc3fdb09019dd126ce45785bcaee41bc95
SHA=495204e58d6386b018e945ba73067345791c1bf5940ee9157cffc526d6f5f2e7
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
[[ -d "$LABS" ]] || { echo "STOP: set LABS to your Labs checkout"; exit 1; }
if [[ -z "${ARCHIVE:-}" ]]; then
  mapfile -d '' -t matches < <(find "$ROOT" -type f -name "$NAME.tar.xz" -print0)
  [[ ${#matches[@]} -eq 1 ]] || { echo "STOP: set ARCHIVE to exact original archive (found ${#matches[@]})"; exit 1; }
  ARCHIVE="${matches[0]}"
fi
printf '%s  %s\n' "$SHA" "$ARCHIVE" | sha256sum -c -
git -C "$LABS" cat-file -e "$PIN^{commit}" || git -C "$LABS" fetch origin refs/tags/restmemory-c4-qualified-20261215
mkdir -p "$LABS/build/evidence"
RUN=$(mktemp -d "$LABS/build/evidence/RESTMEMORY-C4-04A-A0-XXXXXXXX")
echo "EVIDENCE=$RUN"
trap 'rc=$?; printf "%s\n" "$rc" > "$RUN/gate-exit.txt"; echo "EXIT=$rc EVIDENCE=$RUN"' EXIT
for file in summarize-restmemory-c4-03-unified.py test-summarize-restmemory-c4-03-unified.py; do
  git -C "$LABS" show "$PIN:scripts/$file" > "$RUN/$file"
done
sha256sum "$RUN/"*.py | tee "$RUN/parser-sha256.txt"
python3 "$RUN/test-summarize-restmemory-c4-03-unified.py" 2>&1 | tee "$RUN/parser-tests.log"
mkdir "$RUN/extracted" "$RUN/original"
tar -xJf "$ARCHIVE" -C "$RUN/extracted"
DATA="$RUN/extracted/$NAME"
[[ -f "$DATA/execution-order.tsv" && -d "$DATA/bench" ]]
for f in samples.tsv absolute-medians.tsv pairwise.tsv paired-vs-official.tsv paired-adjacent.tsv; do
  cp -- "$DATA/$f" "$RUN/original/$f"
done
python3 "$RUN/summarize-restmemory-c4-03-unified.py" "$DATA" "$SQLID" | tee "$RUN/summary.log"
python3 -E - "$DATA" "$RUN/original" <<'PY'
import csv, re, sys
from pathlib import Path
root, old = map(Path, sys.argv[1:])
def read(p):
    with p.open(newline='') as f:
        return list(csv.DictReader(f, delimiter='\t'))
rows = read(root / 'samples.tsv')
assert len(rows) == 450
assert len({(r['variant'],r['rows'],r['repetition']) for r in rows}) == 450
for r in rows:
    log = (root/'bench'/r['variant']/r['rows']/r['repetition']/'test.log').read_text(errors='replace')
    vals = re.findall(r'^BENCH_MEMORY after_idle VmHWM:\s+(\d+)\s+kB$', log, re.M)
    assert len(vals) == 1 and int(vals[0]) == int(r['peak_rss_kib'])
assert [{k:v for k,v in r.items() if k != 'peak_rss_kib'} for r in rows] == [{k:v for k,v in r.items() if k != 'peak_rss_kib'} for r in read(old/'samples.tsv')]
for name in ('absolute-medians.tsv','pairwise.tsv','paired-vs-official.tsv','paired-adjacent.tsv'):
    def timings(p):
        return [r for r in read(p) if r['metric'] != 'peak_rss_kib']
    assert timings(root/name) == timings(old/name), name
print('PASS: 450 full RSS values match raw logs; all timing TSV rows unchanged')
PY
printf '%s  %s\n' "$SHA" "$ARCHIVE" | sha256sum -c -
echo '===== C4-04A-A0 PASS ====='
