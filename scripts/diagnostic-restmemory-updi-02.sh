#!/usr/bin/env bash
set -Eeuo pipefail
# Color only the terminal stream; tee stores the unmodified compiler/test output.
COLOR=0
if [[ -t 1 && ${TERM:-dumb} != dumb && ! -v NO_COLOR ]]; then COLOR=1; fi
colorize() {
  if (( COLOR == 0 )); then cat; return; fi
  awk '{
    c=""; l=tolower($0)
    if (l ~ /fatal:|error:|\[fail\]|outside_budget|not_qualified|^stop:/) c="31"
    else if (l ~ /warning:|inconclusive/) c="33"
    else if (l ~ /native pass|all tests passed|within_budget|qualified| pass/) c="32"
    else if (l ~ /compiling|linking|===== build/) c="35"
    else if (l ~ /===== bench|^phase_100k|^overhead|^restmemory_profile|^realistic_bench|^realistic_delta|^c5_delta|^c5_fixed_bench|^c5_state/) c="36"
    else if (l ~ /note:|hint:/) c="90"
    if (c!="") printf "\033[%sm%s\033[0m\n",c,$0; else print; fflush()
  }'
}
ROOT="${RESTMEMORY_ROOT:-$HOME/MyProjects/Dev-Projects}"
EVID="${RESTMEMORY_EVIDENCE_DIR:-$ROOT/labs/mormot2-labs/build/evidence}"
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"
umask 077
# A single process-group deadline covers all cloning, builds and tests.
mkdir -p "$EVID" "$ROOT/worktrees"
if [[ $# == 0 ]]; then
  exec 9>"$ROOT/worktrees/restmemory-c4-03-unified.lock"
  flock -n 9
  RUN=$(mktemp -d "$EVID/RESTMEMORY-UPDI-02-XXXXXXXX")
  cp -- "$0" "$RUN/runner.sh"
  rc=0
  timeout --signal=TERM --kill-after=5s 880s bash "$0" --worker "$RUN" 2>&1 |
    tee "$RUN/console.log" | colorize || rc=$?
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if (( rc != 0 )); then echo 'INCOMPLETE_OR_FAILED' > "$RUN/updi.verdict"; fi
  tar -cJf "$RUN.tar.xz" -C "$EVID" "$(basename "$RUN")"
  (cd "$EVID"; sha256sum "$(basename "$RUN").tar.xz") > "$RUN.tar.xz.sha256"
  echo "EXIT=$rc EVIDENCE=$RUN.tar.xz CHECKSUM=$RUN.tar.xz.sha256"
  exit "$rc"
fi
[[ $# == 2 && $1 == --worker ]] || exit 2
RUN=$2
# Worker output is captured as plain text; the parent colors the terminal.
COLOR=0
[[ -d "$RUN" && -f "$RUN/runner.sh" ]] || exit 2
R1=4b97ca8626a827270eab4a316d26e83ee6677240
FIXED=fdf0c21f94e2884546ef1481f0bc0bdd671a1fb8
FINAL=19f24d596f5e9facca78e68beee236c8e4720c1f
LAB=8b27b785c05d191f60803c64c5f59b5198ba77c3
UNIT=src/orm/mormot.orm.storage.pas
CPU=2
ROWS=100000
stop() { echo "STOP: $*" >&2; exit 1; }
for cmd in git sha256sum python3 flock timeout openssl tar xz taskset ldd lscpu pgrep; do
  command -v "$cmd" >/dev/null || stop "Missing $cmd"
done
command -v "${FPC_BIN:-fpc}" >/dev/null || stop 'FPC 3.2.5 launcher missing'
NAME=53e-restmemory-tracking
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
export LC_ALL=C GIT_TERMINAL_PROMPT=0
export FPC_BIN; FPC_BIN=$(command -v "${FPC_BIN:-fpc}")
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || stop 'Expected FPC 3.2.5'
PPC=$(command -v "$("$FPC_BIN" -PB)")
check() { printf '%s  %s\n' "$1" "$2" | sha256sum -c -; }
check 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b "$FPC_BIN"
check cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13 "$PPC"
check 4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592 "$STATIC/sha512-x64sse4.o"
check 62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3 "$STATIC/crc32c64.o"
check 195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5 "$STATIC/libdeflatepas.a"
if [[ -n "${RESTMEMORY_SQLITE_LIB_DIR:-}" ]]; then export LD_LIBRARY_PATH="$RESTMEMORY_SQLITE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"; fi
SQLITE_LIB=$(python3 -I - "$SQLID" <<'PYSQL'
import ctypes as C, sys
from pathlib import Path
class Info(C.Structure):
    _fields_=[('name',C.c_char_p),('base',C.c_void_p),('symbol',C.c_char_p),('address',C.c_void_p)]
lib=C.CDLL('libsqlite3.so.0'); lib.sqlite3_sourceid.restype=C.c_char_p
assert lib.sqlite3_sourceid().decode()==sys.argv[1]
fn=C.CDLL(None).dladdr; fn.argtypes=[C.c_void_p,C.POINTER(Info)]; fn.restype=C.c_int
info=Info(); assert fn(C.cast(lib.sqlite3_sourceid,C.c_void_p),C.byref(info)) and info.name
print(Path(info.name.decode()).resolve(strict=True))
PYSQL
)
check 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a "$SQLITE_LIB"
[[ "$(openssl version)" == OpenSSL\ 4.1.1* ]]
if pgrep -x ppcx64 >/dev/null || pgrep -x lazbuild >/dev/null; then echo 'STOP: compiler active'; exit 1; fi
W=$(mktemp -d "$ROOT/worktrees/restmemory-updi-XXXXXXXX")
RT=$(mktemp -d /tmp/m2updi-XXXXXXXX)
printf '%s\n%s\n' "$W" "$RT" > "$RUN/worktrees.txt"
{
  date -Is; uname -a; lscpu; openssl version; python3 -V
  printf '%s\n' "R1=$R1" "FIXED=$FIXED" "FINAL=$FINAL" "LAB=$LAB" "BENCH_CPU=$CPU" "ROWS=$ROWS" "MM=rtl"
  sha256sum "$RUN/runner.sh" "$FPC_BIN" "$PPC" "$SQLITE_LIB" "$STATIC/sha512-x64sse4.o" "$STATIC/crc32c64.o" "$STATIC/libdeflatepas.a"
  for f in topology/{thread_siblings_list,core_id,physical_package_id} cpufreq/{scaling_driver,scaling_governor,scaling_min_freq,scaling_max_freq}; do
    printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/$f" 2>/dev/null || echo unavailable
  done
} > "$RUN/provenance.log"
grep -Fq 'AMD Ryzen 9 6900HX' /proc/cpuinfo || stop 'Expected Ryzen 9 6900HX'
[[ $(cat "/sys/devices/system/cpu/cpu$CPU/topology/core_id") == 1 ]] || stop 'Expected CPU2 on physical core 1'
python3 -I -c 'import os; assert 2 in os.sched_getaffinity(0)'
git clone --bare --single-branch --branch research/restmemory-updi-02 https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-updi-02 https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
fwgit() { git --git-dir="$W/fw.git" "$@"; }
labgit() { git --git-dir="$W/labs.git" "$@"; }
fwgit merge-base --is-ancestor "$FIXED" "$R1"
[[ "$(fwgit rev-parse "$FINAL^")" == "$R1" ]] || stop "Unexpected candidate parent"
[[ "$(fwgit diff --name-only "$FIXED" "$FINAL")" == "$UNIT" ]] || stop 'Unexpected candidate scope'
fwgit -c core.whitespace=cr-at-eol diff --check "$R1" "$FINAL"
[[ "$(fwgit diff --name-only "$R1" "$FINAL")" == "$UNIT" ]] || stop "Unexpected UPDI-02 scope"
fwgit diff "$R1" "$FINAL" > "$RUN/candidate.diff"
fwgit log --format='%H %s' "$FIXED..$FINAL" > "$RUN/framework.log"
checkout_framework() {
  local label=$1 pin=$2 blob=$3 tree="$W/$1"
  fwgit worktree add --detach "$tree" "$pin"
  [[ $(git -C "$tree" rev-parse HEAD) == "$pin" ]] || stop "Revision $label"
  [[ $(git hash-object --no-filters "$tree/$UNIT") == "$blob" ]] || stop "Storage blob $label"
  mkdir -p "$tree/static/x86_64-linux"
  cp -a "$STATIC/." "$tree/static/x86_64-linux/"
  for f in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do cmp "$STATIC/$f" "$tree/static/x86_64-linux/$f"; done
  git -C "$tree" diff --exit-code HEAD
  sha256sum "$tree/$UNIT" >> "$RUN/provenance.log"
}
checkout_lab() {
  local tree="$W/labs-$1"
  labgit worktree add --detach "$tree" "$LAB"
  [[ $(git -C "$tree" rev-parse HEAD) == "$LAB" ]] || stop 'Lab revision'
  [[ $(git hash-object "$tree/labs/$NAME/main.pas") == a5d958436f379d6601106aebe42f66965f22ed09 ]] || stop 'Lab source'
  [[ $(git hash-object "$tree/labs/$NAME/c5-hardening.inc") == 0f019d3109a248c6066b38c1cae86588f1176ee7 ]] || stop 'Hardening cases'
  [[ $(git hash-object "$tree/scripts/build-labs.sh") == 8b1c5672983e8b222934fffd8fed49752d27db83 ]] || stop 'Lab builder'
  git -C "$tree" diff --exit-code HEAD
}
checkout_framework candidate "$FINAL" 6ed479c023b1e6ea6e6737c6afcabb8da723f8de
checkout_framework corrected "$FIXED" 9bbe8e7b10f78beab4566e099df3b758018e7143
checkout_framework r1 "$R1" 06859d0e29d0633ef8b076dab822c500be74bac5
checkout_lab native
export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=0 LAB_RESTMEMORY_PROFILE=0
build_lab() {
  local label=$1 fw=$2 pin=$3 profile=$4 c5=$5 extra=$6
  local tree="$W/labs-$label"
  d="$RUN/$label-$profile"
  mkdir -p "$d"
  echo "===== BUILD $label $profile =====" | colorize
  (cd "$d"
   export MORMOT_DIR="$W/$fw" LAB_MORMOT_SHA="$pin" LAB_BUILD_PROFILE="$profile"
   export LAB_RESTMEMORY_C5="$c5" LAB_RESTMEMORY_C503=0 LAB_RESTMEMORY_UPDI_FAULTS="$extra"
   bash "$tree/scripts/build-labs.sh" "$NAME"
  ) 2>&1 | tee "$d/build.log" | colorize
  bin="$tree/build/benchmarks/$NAME/$NAME"
  if [[ $profile == debug ]]; then bin="$tree/build/labs/$NAME/$NAME"; fi
  sha256sum "$bin" > "$d/binary.sha256"
  ldd "$bin" > "$d/ldd.log"
  if grep -Fq 'not found' "$d/ldd.log"; then stop "Unresolved libraries in $d"; fi
}
native_probe() {
  local probe=$1 q="$d/mode-$mode/$1"
  local -a args=()
  mkdir -p "$q"
  if [[ $probe != ordinary ]]; then args=("$probe"); fi
  (cd "$q"
   RESTMEMORY_DIRTY_INDEX="$mode" HEAPTRC="log=$q/heaptrc.log" timeout --foreground 90s "$bin" "${args[@]}"
  ) > "$q/test.log" 2>&1 || { cat "$q/test.log"; stop "Native $probe"; }
  grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
  grep -Fq 'All tests passed successfully.' "$q/test.log"
  grep -Eq '^NATIVE_RESULT assertions=[1-9][0-9]* failed=0 cases_failed=0$' "$q/test.log"
  [[ $(grep -Ec '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log") == 1 ]] || stop "HeapTrc $q"
  if [[ $probe == c5-index ]]; then [[ $(grep -c '^C5_WIRE_MATCH epoch=' "$q/test.log") == 3 ]]; fi
  printf '%s\t%s\t%s\n' "$mode" "$probe" "$(grep '^NATIVE_RESULT' "$q/test.log")" >> "$RUN/native.tsv"
  echo "NATIVE PASS mode=$mode $probe"
}
printf 'mode\tprobe\tresult\n' > "$RUN/native.tsv"
build_lab native candidate "$FINAL" debug 1 1
for mode in 0 1; do
  for probe in ordinary engine-mask empty-deletion c3-edge; do native_probe "$probe"; done
done
mode=0
native_probe c5-index
native_probe c5-crossover
sha256sum -c "$d/binary.sha256"
echo '===== UPDI FOCUSED NATIVE PASS ====='
# The official headless candidate suite includes StorageTrackChangesFailure
# from the maintainer's corrected upstream, unchanged.
for path in test/mormot2tests.dpr test/test.orm.sqlite3.pas test/test.orm.threads.pas; do
  cmp "$W/corrected/$path" "$W/candidate/$path"
done
UNITS=
INCLUDES=
SUPPRESS_WARN='-vm11047,6058,6018,5093,5092,5091,5060,5058,5057,5044,5028,5024,5023,4082,4081,4079,4056,4055,3175,3177,3187,3124,3123,5059,5033,5036,5043,5037,5089,5090'
printf 'variant\tgroups\tassertions\tfailed\texit\tverdict\n' > "$RUN/results.tsv"

for variant in candidate; do
  SRC="$W/$variant/src"
  UNITS="$SRC/app;$SRC/core;$SRC/crypt;$SRC/db;$SRC/lib;$SRC/net;$SRC/orm;$SRC/rest;$SRC/soa;$SRC/script;$SRC/misc;$SRC/tools/mget;$SRC/tools/ecc;$SRC/tools/jop"
  INCLUDES="$SRC;$SRC/core;$SRC/net"
  BIN="$RT/$variant"
  mkdir -p "$BIN/lib" "$BIN/data" "$RT/tmp/$variant"
  echo "===== BUILD $variant ====="
  if "$FPC_BIN" -MDelphi -Sci -Ci -g -gl -gw2 -Xg \
    -k'-rpath=$ORIGIN' -k"-L$BIN" \
    -Tlinux -Px86_64 \
    -O3 -uFPC_NO_DEFAULT_MEMORYMANAGER -uFPC_X64MM \
    -uFPC_LIBCMM -dNOSQLITE3STATIC \
    -CX -XX -veiq -v-n-h- $SUPPRESS_WARN \
    -Fi"$INCLUDES" -Fu"$UNITS" \
    -Fl"$W/$variant/static/x86_64-linux" \
    -FU"$BIN/lib" -FE"$BIN" -o"$BIN/mormot2tests" \
    -B -Se1 "$W/$variant/test/mormot2tests.dpr" \
    2>&1 | tee "$RUN/$variant-build.log" | colorize; then
    :
  else
    rc=$?
    stop "Build $variant failed (exit $rc)"
  fi
  sha256sum "$BIN/mormot2tests" > "$RUN/$variant-binary.sha256"
  ldd "$BIN/mormot2tests" > "$RUN/$variant-ldd.log"
  if grep -Fq 'not found' "$RUN/$variant-ldd.log"; then
    cat "$RUN/$variant-ldd.log"
    stop "Unresolved runtime library for $variant"
  fi
  echo "===== RUN $variant --nontp --fullthreads ====="
  if (
    cd "$BIN"
    export TMPDIR="$RT/tmp/$variant"
    timeout --foreground 180 ./mormot2tests --nontp --fullthreads
  ) 2>&1 | tee "$RUN/$variant-test.log" | colorize; then
    rc=0
  else
    rc=$?
  fi
  printf '%s\n' "$rc" > "$RUN/$variant-exit.txt"
  if [[ "$rc" != 0 ]]; then
    stop "Official headless suite failed for $variant (exit $rc)"
  fi
  if ! grep -Fq 'OpenSSL 4.1.1' "$RUN/$variant-test.log"; then
    stop "OpenSSL 4.1.1 not reported by $variant test executable"
  fi
  if ! grep -Fq '3.54.1' "$RUN/$variant-test.log"; then
    stop "SQLite 3.54.1 not reported by $variant test executable"
  fi
  sha256sum -c "$RUN/$variant-binary.sha256"
  git -C "$W/$variant" diff --exit-code HEAD
done
python3 -I - "$RUN" <<'PY'
import re,sys,pathlib
p=pathlib.Path(sys.argv[1])/'candidate-test.log'
t=p.read_text(errors='replace')
g=re.findall(r"Total failed:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)\s*-\s*(.+?)\s+(PASSED|FAILED)",t)
o=re.findall(r"Total assertions failed for all test suits:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)",t)
def n(x): return int(re.sub(r'\D','',x))
assert len(g)==21 and len(o)==1 and all(n(x)==0 and z=='PASSED' for x,y,k,z in g)
assert n(o[0][0])==0 and n(o[0][1])==sum(n(y) for x,y,k,z in g)
assert '! All tests passed successfully.' in t
(pathlib.Path(sys.argv[1])/'official-summary.tsv').write_text('groups\tassertions\tfailed\n21\t%d\t0\n'%n(o[0][1]))
print('UPDI OFFICIAL HEADLESS PASS')
PY
for build in r1 corrected indexed; do
  checkout_lab "$build"
  case "$build" in
    r1) build_lab "$build" r1 "$R1" benchmark 1 0 ;;
    corrected) build_lab "$build" corrected "$FIXED" benchmark 0 0 ;;
    indexed) build_lab "$build" candidate "$FINAL" benchmark 1 0 ;;
  esac
done
printf 'rep\tposition\tvariant\twarmup\n' > "$RUN/order.tsv"
variants=(corrected r1 disabled indexed)
for rep in {0..4}; do
  for pos in {0..3}; do
    v=${variants[$(((pos+rep)%4))]}
    build=$v; mode=0
    case "$v" in disabled) build=indexed ;; indexed|r1) mode=1 ;; esac
    q="$RUN/bench/$ROWS/$rep/$v"
    mkdir -p "$q"
    { date -Is; cat /proc/loadavg; grep -E '^MemAvailable:|^SwapFree:' /proc/meminfo; grep "^cpu$CPU " /proc/stat; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/scaling_cur_freq" 2>/dev/null || true; } > "$q/environment.log"
    echo "===== BENCH $((rep*4+pos+1))/20 $v ====="
    (cd "$q"; RESTMEMORY_DIRTY_INDEX="$mode" taskset -c "$CPU" timeout --foreground 90s "$W/labs-$build/build/benchmarks/$NAME/$NAME" c5-fixed-mixed "$ROWS") 2>&1 | tee "$q/test.log"
    grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
    grep -Fxq 'C5_FIXED_ORACLE PASS' "$q/test.log"
    printf '%s\t%s\t%s\t%s\n' "$rep" "$pos" "$v" "$((rep==0))" >> "$RUN/order.tsv"
  done
done
for build in r1 corrected indexed; do sha256sum -c "$RUN/$build-benchmark/binary.sha256"; done
python3 -I - "$RUN" <<'PY'
import csv,pathlib,re,statistics,sys
root=pathlib.Path(sys.argv[1])
vs=('corrected','r1','disabled','indexed')
data={}
for r in range(5):
 for v in vs:
  t=(root/'bench'/'100000'/str(r)/v/'test.log').read_text().splitlines()
  ls=[x for x in t if x.startswith('C5_FIXED_BENCH ')]
  assert len(ls)==1
  d=dict((k,int(y)) for k,y in (x.split('=') for x in ls[0].split()[1:]))
  assert d['rows']==100000 and d['fixed_dirty']==100 and d['churn']==16
  assert all(x>=0 for x in d.values())
  enabled=int(v in ('r1','indexed'))
  states=[x for x in t if x.startswith('C5_STATE ')]
  expected=[f'C5_STATE phase={phase} enabled={enabled} pending={pending} scan=0'
            for phase,pending in (('idle-before',0),('fixed-before',100*enabled),
                                   ('fixed-after',0),('mixed-after',0))]
  assert states==expected,(r,v,states,expected)
  rss=[re.fullmatch(r'FIXED_MEMORY\s+VmHWM:\s+(\d+)\s+kB\s*',x)
       for x in t if x.startswith('FIXED_MEMORY ')]
  assert len(rss)==1 and rss[0],(r,v,rss)
  d['peak_rss_kib']=int(rss[0][1])
  assert d['peak_rss_kib']>0
  d['fixed_total_us']=d['fixed_mutation_us']+d['fixed_flush_us']
  data[r,v]=d
metrics=('seed_add_us','seed_flush_us','seed_total_us','idle100_us',
         'fixed_mutation_us','fixed_flush_us','fixed_total_us','mixed_update_us',
         'mixed_add_us','mixed_delete_us','mixed_flush_us','mixed_total_us','peak_rss_kib')
with (root/'samples.tsv').open('w',newline='') as f:
 w=csv.writer(f,delimiter='\t')
 w.writerow(('rep','variant','warmup',*metrics))
 for r in range(5):
  for v in vs:
   w.writerow((r,v,int(r==0),*(data[r,v][m] for m in metrics)))
with (root/'diagnostic.tsv').open('w',newline='') as f:
 w=csv.writer(f,delimiter='\t')
 w.writerow(('metric','candidate','reference','median_candidate','median_reference','median_paired_pct','min_paired_pct','max_paired_pct','faster_pairs'))
 for m in metrics:
  for v,b in (('r1','corrected'),('disabled','corrected'),('indexed','corrected'),('indexed','r1')):
   a=[data[r,v][m] for r in range(1,5)]; z=[data[r,b][m] for r in range(1,5)]
   p=[100*(x/y-1) for x,y in zip(a,z)] if all(z) else None
   w.writerow((m,v,b,statistics.median(a),statistics.median(z),*(('NA',)*3 if p is None else (round(statistics.median(p),3),round(min(p),3),round(max(p),3))),sum(x<y for x,y in zip(a,z))))
PY
cat "$RUN/diagnostic.tsv"
echo 'DIAGNOSTIC_COMPLETE_NOT_QUALIFIED' > "$RUN/updi.verdict"
echo '===== UPDI-02 DIAGNOSTIC COMPLETE ====='
