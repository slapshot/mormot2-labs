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
OFFICIAL=80bfb37efa3dadca3d91ba789af220b55e46dc87
BASE=4057ba7ec219c60e0e183d0115647e35c4698cb1
LEGACY=f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7
BOUNDED=abcc2ff89d44ec73b667c38a8cb06ad65ee0e552
R1=ceb984d9114fe0e8931b49f7ce7d32d8497b179f
FINAL=4d87dbe15ff43245251da0e01ec7e4176a8739ac
LAB=cfe442bca48a695571a8f29734ca2ce75be3622e
PROTOCOL=4e72bf9364dfab9a835e7c187058db0e2711b6bd
UNIT=src/orm/mormot.orm.storage.pas
CPU=2
stop() { echo "STOP: $*" >&2; exit 1; }
[[ $# -le 1 ]] || stop 'Usage: diagnostic-restmemory-c5-05.sh [100000|1000000]'
ROWS=${1:-100000}
case "$ROWS" in
  100000|1000000) ;;
  *) stop 'Expected 100000 or 1000000' ;;
esac
FULL=1 # retain original CPU/topology checks; this is NOT the C5-04 gate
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
mkdir -p "$EVID" "$ROOT/worktrees"
exec 9>"$ROOT/worktrees/restmemory-c4-03-unified.lock"; flock -n 9
RUN=$(mktemp -d "$EVID/RESTMEMORY-C5-05-DIAG-XXXXXXXX")
W=
RT=
finish() {
  local rc=$?
  trap - EXIT
  set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if ! tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" ||
     ! sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    rc=1
  fi
  if [[ -n "$RT" && "$RT" == /tmp/m2c5-???????? ]]; then rm -rf -- "$RT"; fi
  if [[ $rc == 0 && -n "$W" && "$W" == "$ROOT/worktrees/restmemory-c505-"???????? ]]; then
    rm -rf -- "$W"
  elif [[ -n "$W" ]]; then
    echo "WORKTREES_RETAINED=$W"
  fi
  echo "EXIT=$rc EVIDENCE=$RUN.tar.xz CHECKSUM=$RUN.tar.xz.sha256"
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
W=$(mktemp -d "$ROOT/worktrees/restmemory-c505-XXXXXXXX")
RT=$(mktemp -d /tmp/m2c5-XXXXXXXX)
cp -- "$0" "$RUN/runner.sh"
{
  date -Is; uname -a; lscpu; openssl version; python3 -V
  if command -v lazbuild >/dev/null; then lazbuild --version; fi
  printf '%s\n' "OFFICIAL=$OFFICIAL" "BASE=$BASE" "LEGACY=$LEGACY" "BOUNDED=$BOUNDED" \
    "FINAL=$FINAL" "LAB=$LAB" "PROTOCOL=$PROTOCOL" "DIAGNOSTIC=1" "ROWS=$ROWS" "R1=$R1" "BENCH_CPU=$CPU" "MM=rtl"
  sha256sum "$RUN/runner.sh" "$FPC_BIN" "$PPC" "$SQLITE_LIB" \
    "$STATIC/sha512-x64sse4.o" "$STATIC/crc32c64.o" "$STATIC/libdeflatepas.a"
  taskset -pc $$
  for f in topology/{thread_siblings_list,core_id,physical_package_id} cpufreq/{scaling_driver,scaling_governor,scaling_min_freq,scaling_max_freq}; do
    printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/$f" 2>/dev/null || echo unavailable
  done
  cat /sys/devices/system/cpu/smt/active 2>/dev/null || true
} > "$RUN/provenance.log"
if (( FULL )); then
  grep -Fq 'AMD Ryzen 9 6900HX' /proc/cpuinfo || stop 'Expected Ryzen 9 6900HX'
  [[ $(cat "/sys/devices/system/cpu/cpu$CPU/topology/core_id") == 1 ]] || stop 'Expected CPU2 on physical core 1'
  python3 -I -c 'import os; assert 2 in os.sched_getaffinity(0)'
fi
git clone --bare --single-branch --branch research/restmemory-c5-05 https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c5-05 https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
fwgit() { git --git-dir="$W/fw.git" "$@"; }
labgit() { git --git-dir="$W/labs.git" "$@"; }
[[ "$(fwgit diff --name-only "$OFFICIAL" "$FINAL")" == "$UNIT" ]] || stop 'Unexpected framework scope'
fwgit -c core.whitespace=cr-at-eol diff --check "$BOUNDED" "$FINAL"
fwgit log --format='%H %s' "$BOUNDED..$FINAL" > "$RUN/framework.log"
[[ "$(fwgit rev-parse "$FINAL^")" == "$R1" ]] || stop 'Unexpected candidate parent'
[[ "$(fwgit diff --name-only "$R1" "$FINAL")" == "$UNIT" ]] || stop 'Unexpected candidate scope'
fwgit -c core.whitespace=cr-at-eol diff --check "$R1" "$FINAL"
fwgit diff "$R1" "$FINAL" > "$RUN/candidate.diff"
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
  [[ $(git hash-object "$tree/labs/$NAME/main.pas") == 3e6cf711255f236b9e7905a6db42947772dbc1dd ]] || stop 'Lab source'
  [[ $(git hash-object "$tree/labs/$NAME/c5-hardening.inc") == 0f019d3109a248c6066b38c1cae86588f1176ee7 ]] || stop 'Hardening cases'
  [[ $(git hash-object "$tree/scripts/build-labs.sh") == 2b6d66cecbd29ae4108745170bf155e576306f65 ]] || stop 'Lab builder'
  git -C "$tree" diff --exit-code HEAD
}
checkout_framework hardened "$FINAL" e59de0ab13915ff31905e594156e154ec21e7c9c
checkout_lab native
export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1 LAB_RESTMEMORY_PROFILE=0
build_lab() {
  local label=$1 fw=$2 pin=$3 profile=$4 c5=$5 extra=$6
  local tree="$W/labs-$label"
  d="$RUN/$label-$profile"
  mkdir -p "$d"
  echo "===== BUILD $label $profile =====" | colorize
  (cd "$d"
   export MORMOT_DIR="$W/$fw" LAB_MORMOT_SHA="$pin" LAB_BUILD_PROFILE="$profile"
   export LAB_RESTMEMORY_C5="$c5" LAB_RESTMEMORY_C503="$extra"
   bash "$tree/scripts/build-labs.sh" "$NAME"
  ) 2>&1 | tee "$d/build.log" | colorize
  bin="$tree/build/benchmarks/$NAME/$NAME"
  if [[ $profile == debug ]]; then bin="$tree/build/labs/$NAME/$NAME"; fi
  sha256sum "$bin" > "$d/binary.sha256"
  ldd "$bin" > "$d/ldd.log"
  if grep -Fq 'not found' "$d/ldd.log"; then stop "Unresolved libraries in $d"; fi
}
native_probe() {
  local probe=$1 assertions=$2 q="$d/mode-$mode/$1"
  local -a args=()
  mkdir -p "$q"
  if [[ $probe != ordinary ]]; then args=("$probe"); fi
  (cd "$q"
   RESTMEMORY_DIRTY_INDEX="$mode" HEAPTRC="log=$q/heaptrc.log" timeout 300 "$bin" "${args[@]}"
  ) > "$q/test.log" 2>&1 || { cat "$q/test.log" | colorize; stop "Native $probe"; }
  grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log" || stop "Missing SQL provenance $q"
  grep -Fq 'All tests passed successfully.' "$q/test.log"
  grep -Eq "NATIVE_RESULT assertions=$assertions failed=0 cases_failed=0$" "$q/test.log" ||
    { cat "$q/test.log" | colorize; stop "Unexpected assertion summary $q"; }
  if [[ $profile == debug ]]; then
    [[ $(grep -Ec '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log") == 1 ]] || stop "HeapTrc $q"
    if grep -Eq '^[[:space:]]*[1-9][0-9]*[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; then stop "Leak $q"; fi
  fi
  if [[ $probe == c5-hardening ]]; then
    [[ $(grep -c '^C503_WIRE seed=' "$q/test.log") == 32 ]] || stop 'Missing wire epochs'
    for seed in 19331 160326 8675309 31415926; do
      for epoch in {0..7}; do
        grep -Eq "^C503_WIRE seed=$seed epoch=$epoch scan=$((epoch%2)) bytes=[1-9][0-9]*$" "$q/test.log"
      done
    done
    if [[ $profile == debug ]]; then grep -Fq 'C503_FAULTS completed' "$q/test.log"; fi
  fi
  if [[ $probe == c5-index ]]; then [[ $(grep -c '^C5_WIRE_MATCH epoch=' "$q/test.log") == 3 ]]; fi
  printf '%s\t%s\t%s\t%s\n' "$profile" "$mode" "$probe" "$(grep -o 'NATIVE_RESULT.*' "$q/test.log")" >> "$RUN/native.tsv"
  echo "NATIVE PASS $profile mode=$mode $probe" | colorize
}
# Diagnostic smoke only; full correctness qualification remains a separate gate.
printf 'profile\tmode\tprobe\tresult\n' > "$RUN/native.tsv"
profile=debug
build_lab native hardened "$FINAL" "$profile" 1 faults
for mode in 0 1; do
  native_probe c4-edge 107
  native_probe c5-hardening 4566
  if [[ $mode == 1 ]]; then
    native_probe c5-index 103
    native_probe c5-crossover 9
  fi
done
sha256sum -c "$d/binary.sha256"
echo '===== DIAGNOSTIC SMOKE PASS ====='
checkout_framework timing-base "$BASE" e997c78c39fafbdb66f9f77303f0a13a23e4b7f3
checkout_framework timing-r1 "$R1" c42aa5dcf6b80eac7d79449b42c8f5d2a7eb2a8a
for build in base r1 candidate; do
  checkout_lab "$build"
  case "$build" in
    base) build_lab "$build" timing-base "$BASE" benchmark 0 0 ;;
    r1) build_lab "$build" timing-r1 "$R1" benchmark 1 0 ;;
    candidate) build_lab "$build" hardened "$FINAL" benchmark 1 0 ;;
  esac
  if command -v objdump >/dev/null; then
    # Symbols may be absent from benchmark builds; do not infer assembly in that case.
    objdump -t "$bin" | grep -i capturetrackedchanges > "$d/capture-symbols.txt" || true
  fi
done
printf 'rep\tposition\tvariant\twarmup\n' > "$RUN/order.tsv"
variants=(base r1-disabled candidate-disabled r1-indexed candidate-indexed)
for rep in {0..5}; do
  for pos in {0..4}; do
    idx=$(( (pos + rep) % 5 ))
    v=${variants[idx]}
    case "$v" in
      base) build=base; mode=0 ;;
      r1-disabled) build=r1; mode=0 ;;
      candidate-disabled) build=candidate; mode=0 ;;
      r1-indexed) build=r1; mode=1 ;;
      candidate-indexed) build=candidate; mode=1 ;;
    esac
    q="$RUN/bench/$ROWS/$rep/$v"
    mkdir -p "$q"
    { date -Is; cat /proc/loadavg; grep -E '^MemAvailable:|^SwapFree:' /proc/meminfo; grep "^cpu$CPU " /proc/stat; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/scaling_cur_freq" 2>/dev/null || true; } > "$q/environment.log"
    if [[ $ROWS == 1000000 ]]; then
      available=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
      (( available >= 6291456 )) || stop 'Insufficient memory for 1M'
    fi
    echo "===== DIAGNOSTIC $((rep*5+pos+1))/30 rows=$ROWS rep=$rep $v ====="
    (
      cd "$q"
      if [[ $ROWS == 1000000 ]]; then ulimit -v 4194304; fi
      RESTMEMORY_DIRTY_INDEX="$mode" taskset -c "$CPU" timeout 300 "$W/labs-$build/build/benchmarks/$NAME/$NAME" c5-fixed-mixed "$ROWS"
    ) 2>&1 | tee "$q/test.log" | colorize
    grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
    grep -Fxq 'C5_FIXED_ORACLE PASS' "$q/test.log"
    printf '%s\t%s\t%s\t%s\n' "$rep" "$pos" "$v" "$((rep==0))" >> "$RUN/order.tsv"
  done
done
for build in base r1 candidate; do sha256sum -c "$RUN/$build-benchmark/binary.sha256"; done
python3 -I - "$RUN" "$ROWS" <<'PY'
import csv, pathlib, statistics, sys
root, n = pathlib.Path(sys.argv[1]), int(sys.argv[2])
variants = ('base','r1-disabled','candidate-disabled','r1-indexed','candidate-indexed')
metrics = ('seed_add_us','seed_flush_us','idle100_us','fixed_mutation_us','fixed_flush_us','fixed_total_us','mixed_total_us')
data = {}
for rep in range(6):
    for v in variants:
        p = root / 'bench' / str(n) / str(rep) / v / 'test.log'
        lines = [l for l in p.read_text().splitlines() if l.startswith('C5_FIXED_BENCH ')]
        assert len(lines) == 1, p
        d = {k:int(val) for k,val in (part.split('=') for part in lines[0].split()[1:])}
        assert d['rows'] == n and d['fixed_dirty'] == 100
        d['fixed_total_us'] = d['fixed_mutation_us'] + d['fixed_flush_us']
        data[rep,v] = d
comparisons = [('r1-disabled','base'),('candidate-disabled','base'),('candidate-disabled','r1-disabled'),('candidate-indexed','r1-indexed'),('candidate-indexed','base')]
with (root/'diagnostic.tsv').open('w',newline='') as f:
    w=csv.writer(f,delimiter='\t')
    w.writerow(['metric','candidate','reference','median_candidate_us','median_reference_us','median_paired_pct','min_paired_pct','max_paired_pct','faster_pairs'])
    for metric in metrics:
        for v,ref in comparisons:
            a=[data[r,v][metric] for r in range(1,6)]
            b=[data[r,ref][metric] for r in range(1,6)]
            if any(x == 0 for x in b):
                pct=['NA']*3
            else:
                d=[100*(x/y-1) for x,y in zip(a,b)]
                pct=[round(statistics.median(d),3),round(min(d),3),round(max(d),3)]
            w.writerow([metric,v,ref,statistics.median(a),statistics.median(b),*pct,sum(x<y for x,y in zip(a,b))])
print('Diagnostic only: five measured pairs per comparison; no confirmatory verdict.')
PY
cat "$RUN/diagnostic.tsv"
echo '===== C5-05 DIAGNOSTIC COMPLETE (NOT QUALIFICATION) ====='
