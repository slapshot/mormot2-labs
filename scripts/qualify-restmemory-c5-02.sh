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
BASE=4057ba7ec219c60e0e183d0115647e35c4698cb1
LEGACY=f4ac8ab3e8a9bcd8f1b436a5e68e44486d8974e7
C5=abcc2ff89d44ec73b667c38a8cb06ad65ee0e552
LAB=7a3439a74d8641a33bc0e151b490bdb64d6bc912
LARGE="${RESTMEMORY_LARGE:-0}"
[[ "$LARGE" == 0 || "$LARGE" == 1 ]] || { echo 'STOP: RESTMEMORY_LARGE must be 0 or 1'; exit 2; }
NAME=53e-restmemory-tracking
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
export LC_ALL=C GIT_TERMINAL_PROMPT=0
export FPC_BIN; FPC_BIN=$(command -v "${FPC_BIN:-fpc}")
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]]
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
RUN=$(mktemp -d "$EVID/RESTMEMORY-C5-02-XXXXXXXX")
W=$(mktemp -d "$ROOT/worktrees/restmemory-c5-XXXXXXXX")
finish() {
  local rc=$?; trap - EXIT; set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if ! tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" || ! sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then rc=1; fi
  if [[ $rc == 0 ]]; then rm -rf -- "$W"; else echo "WORKTREES_RETAINED=$W"; fi
  echo "EXIT=$rc EVIDENCE=$RUN.tar.xz CHECKSUM=$RUN.tar.xz.sha256"; exit "$rc"
}
trap finish EXIT
CPU=$(python3 -I - "${RESTMEMORY_CPU:-}" <<'PYCPU'
import os, sys
from pathlib import Path
allowed=sorted(os.sched_getaffinity(0))
def other_core(cpu):
    try:
        topology=Path('/sys/devices/system/cpu')
        first=topology/'cpu0/topology'
        current=topology/f'cpu{cpu}/topology'
        return (current/'thread_siblings_list').read_text()!=(first/'thread_siblings_list').read_text()
    except OSError:
        return cpu>1
cpu=int(sys.argv[1]) if sys.argv[1] else next((c for c in allowed if other_core(c)), allowed[0])
assert cpu in allowed, (cpu, allowed)
print(cpu)
PYCPU
)
command -v taskset >/dev/null
printf 'BENCH_CPU=%s\n' "$CPU"
cp -- "$0" "$RUN/runner.sh"
{ date -Is; uname -a; lscpu; printf 'BASE=%s\nLEGACY=%s\nC5=%s\nLAB=%s\nLARGE=%s\n' "$BASE" "$LEGACY" "$C5" "$LAB" "$LARGE"; openssl version; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true; sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB"; printf 'BENCH_CPU=%s\n' "$CPU"; taskset -pc $$; for f in thread_siblings_list core_id physical_package_id; do printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/topology/$f"; done; for f in scaling_driver scaling_governor scaling_min_freq scaling_max_freq; do printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/$f" 2>/dev/null || true; done; } > "$RUN/provenance.log"
git clone --bare --single-branch --branch research/restmemory-c5-02 https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c5-02 https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
ANALYZER=c47d3f4fb6c8d13ac9f61ccaa9f4d674e6e48964
ANALYZER_BLOB=3961ad55a62c2624e9e25a1f7e2a1dbacd77b283
git --git-dir="$W/labs.git" show "$ANALYZER:scripts/summarize-restmemory-c5-02.py" > "$RUN/summarize.py"
[[ "$(git hash-object "$RUN/summarize.py")" == "$ANALYZER_BLOB" ]]
git --git-dir="$W/labs.git" show 5c202bc2b370be4d79513a79a24c3d2fe7e59f87:scripts/selection-restmemory-c5-02.py > "$RUN/selection.py"
[[ "$(git hash-object "$RUN/selection.py")" == f0efb5d276d3f842179c5e60b7f5cd20d3c9ac5d ]]
sha256sum "$RUN/summarize.py" "$RUN/selection.py" >> "$RUN/provenance.log"
python3 -I - "$RUN" <<'PYCHECK'
from pathlib import Path
import sys
for name in ('summarize.py','selection.py'):
    p=Path(sys.argv[1])/name
    compile(p.read_bytes(),str(p),'exec')
PYCHECK
# Frozen baseline and C5-01 vs bounded C5-02. Disabled C5-02 native tests only.
for v in baseline legacy bounded; do
  if [[ $v == baseline ]]; then
    pin=$BASE; blob=e997c78c39fafbdb66f9f77303f0a13a23e4b7f3
    export LAB_RESTMEMORY_C5=0
    profiles=(benchmark)
  elif [[ $v == legacy ]]; then
    pin=$LEGACY; blob=60f77aba94912c556ac66979bb2b86e96d068f44
    export LAB_RESTMEMORY_C5=1
    profiles=(benchmark)
  else
    pin=$C5; blob=4255293326f424024b24244dcfb9e34266cc2ec3
    export LAB_RESTMEMORY_C5=1
    profiles=(benchmark debug)
  fi
  git --git-dir="$W/fw.git" worktree add --detach "$W/fw-$v" "$pin"
  git --git-dir="$W/labs.git" worktree add --detach "$W/labs-$v" "$LAB"
  [[ "$(git hash-object --no-filters "$W/fw-$v/src/orm/mormot.orm.storage.pas")" == "$blob" ]]
  [[ "$(git hash-object --no-filters "$W/labs-$v/labs/$NAME/main.pas")" == d8ad412ea780d1ba34b783c008553f86dcfb4176 ]]
  [[ "$(git hash-object --no-filters "$W/labs-$v/scripts/build-labs.sh")" == 35b097b4ca9a94774dbeb33a07698eedc436a091 ]]
  mkdir -p "$W/fw-$v/static/x86_64-linux"
  cp -a "$STATIC/." "$W/fw-$v/static/x86_64-linux/"
  export MORMOT_DIR="$W/fw-$v" LAB_MORMOT_SHA="$pin" LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1 LAB_RESTMEMORY_PROFILE=0
  for p in "${profiles[@]}"; do
    export LAB_BUILD_PROFILE="$p"
    d="$RUN/$v-$p"; mkdir -p "$d"
    echo "===== BUILD $v $p =====" | colorize
    (cd "$d"; bash "$W/labs-$v/scripts/build-labs.sh" "$NAME") 2>&1 | tee "$d/build.log" | colorize
    bin="$W/labs-$v/build/benchmarks/$NAME/$NAME"
    [[ $p == benchmark ]] || bin="$W/labs-$v/build/labs/$NAME/$NAME"
    sha256sum "$bin" > "$d/binary.sha256"
    ldd "$bin" > "$d/ldd.log"
    if grep -Fq 'not found' "$d/ldd.log"; then cat "$d/ldd.log"; exit 1; fi
    modes=(0)
    if [[ $v == legacy ]]; then modes=(1); fi
    if [[ $v == bounded && $p == benchmark ]]; then modes=(0 1); fi
    if [[ $p == debug ]]; then modes=(1); fi
    for mode in "${modes[@]}"; do
      while read -r probe assertions; do
        q="$d/mode-$mode/$probe"; mkdir -p "$q"
        args=(); [[ $probe == ordinary ]] || args=("$probe")
        (cd "$q"; RESTMEMORY_DIRTY_INDEX="$mode" HEAPTRC="log=$q/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$q/test.log" 2>&1 || { cat "$q/test.log" | colorize; exit 1; }
        grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
        grep -Fq "NATIVE_RESULT assertions=$assertions failed=0 cases_failed=0" "$q/test.log"
        grep -Fq 'All tests passed successfully.' "$q/test.log"
        if [[ $p == debug ]]; then grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; fi
        echo "NATIVE PASS $v $p mode=$mode $probe $assertions" | colorize
      done <<'PROBES'
ordinary 11
mask-diagnostic 84
mask-direct 12
engine-mask 17
c1-blocked 21
c1-resolve 33
c1-concurrent 58
c1-capture 34
issue3 6
empty-deletion 17
delete-logger 6
c3-edge 21
c4-edge 107
PROBES
      if [[ $v != baseline && $mode == 1 ]]; then
        q="$d/mode-$mode/c5-index"; mkdir -p "$q"
        (cd "$q"; RESTMEMORY_DIRTY_INDEX=1 HEAPTRC="log=$q/heaptrc.log" timeout 180 "$bin" c5-index) 2>&1 | tee "$q/test.log" | colorize
        grep -Eq '^NATIVE_RESULT assertions=[1-9][0-9]* failed=0 cases_failed=0' "$q/test.log"
        grep -Fq 'All tests passed successfully.' "$q/test.log"
        if [[ $p == debug ]]; then grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; fi
        [[ $(grep -c '^C5_WIRE_MATCH epoch=' "$q/test.log") == 3 ]]
        echo "NATIVE PASS C5-specific $v $p" | colorize
        if [[ $v == bounded ]]; then
          q="$d/mode-$mode/c5-crossover"; mkdir -p "$q"
          (cd "$q"; RESTMEMORY_DIRTY_INDEX=1 HEAPTRC="log=$q/heaptrc.log" timeout 180 "$bin" c5-crossover) 2>&1 | tee "$q/test.log" | colorize
          grep -Eq '^NATIVE_RESULT assertions=[1-9][0-9]* failed=0 cases_failed=0' "$q/test.log"
          grep -Fq 'All tests passed successfully.' "$q/test.log"
          if [[ $p == debug ]]; then grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; fi
          echo "NATIVE PASS C5 crossover boundary $p" | colorize
        fi
      fi
    done
    if [[ $p == debug ]]; then
      for kind in realistic fixed; do
        q="$d/$kind-smoke"; mkdir -p "$q"
        args=(c5-fixed-mixed 10000)
        if [[ $kind == realistic ]]; then args=(realistic-bench 10000 202612 0); fi
        (cd "$q"; RESTMEMORY_DIRTY_INDEX=1 HEAPTRC="log=$q/heaptrc.log" timeout 300 "$bin" "${args[@]}") 2>&1 | tee "$q/test.log" | colorize
        if [[ $kind == realistic ]]; then grep -Fxq 'REALISTIC_ORACLE PASS scenarios=18' "$q/test.log"; else grep -Fxq 'C5_FIXED_ORACLE PASS' "$q/test.log"; fi
        grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"
        echo "NATIVE PASS C5 $kind debug oracle and heap" | colorize
      done
    fi
  done
done
echo '===== C5 CORRECTNESS GATE PASS =====' | colorize
# Separate 1M campaign: opt-in, memory checked and address-space bounded.
check_large_memory() {
  python3 -I - <<'PYMEM'
from pathlib import Path
available=int(next(l.split()[1] for l in Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:')))*1024
assert available>=6*1024**3, 'STOP: 1M requires >=6 GiB MemAvailable'
# Check finite cgroup v2 limits (if mounted at the conventional location).
for l in Path('/proc/self/cgroup').read_text().splitlines():
    if l.startswith('0::'):
        root=Path('/sys/fs/cgroup')
        p=root/l.split('::',1)[1].lstrip('/')
        while p.is_relative_to(root):
            if (p/'memory.max').is_file():
                limit=(p/'memory.max').read_text().strip()
                if limit!='max':
                    current=int((p/'memory.current').read_text())
                    assert int(limit)-current>=5*1024**3, f'STOP: cgroup memory headroom <5 GiB: {p}'
            if p==root: break
            p=p.parent
PYMEM
}
sizes=(100000)
if [[ $LARGE == 1 ]]; then sizes+=(1000000); check_large_memory; fi
orders=('baseline legacy bounded' 'baseline bounded legacy' 'legacy baseline bounded' 'legacy bounded baseline' 'bounded baseline legacy' 'bounded legacy baseline')
printf 'rows\trep\twarmup\tseed\tslot\torder\n' > "$RUN/execution-order.tsv"
for n in "${sizes[@]}"; do
  for ((rep=0; rep<=6; rep++)); do
    seed=$((202612+rep))
    if (( rep == 0 )); then warmup=1; slot=0; else warmup=0; slot=$((rep-1)); fi
    read -r -a variants <<< "${orders[$slot]}"
    for v in "${variants[@]}"; do
      build=$v; mode=0
      if [[ $v != baseline ]]; then mode=1; fi
      kinds=(realistic fixed); if (( rep%2 )); then kinds=(fixed realistic); fi
      for kind in "${kinds[@]}"; do
        d="$RUN/bench/$n/$rep/$v/$kind"; mkdir -p "$d"
        echo "===== BENCH $n rep=$rep warmup=$warmup $v $kind =====" | colorize
        { date -Is; cat /proc/loadavg; grep -E '^MemAvailable:|^SwapFree:' /proc/meminfo; grep "^cpu$CPU " /proc/stat; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/scaling_cur_freq" 2>/dev/null || true; } > "$d/environment.log"
        if [[ $n == 1000000 ]]; then check_large_memory; fi
        args=(c5-fixed-mixed "$n")
        if [[ $kind == realistic ]]; then args=(realistic-bench "$n" "$seed" "$slot"); fi
        (
          cd "$d"
          if [[ $n == 1000000 ]]; then ulimit -v 4194304; fi
          RESTMEMORY_DIRTY_INDEX="$mode" taskset -c "$CPU" timeout 1800 "$W/labs-$build/build/benchmarks/$NAME/$NAME" "${args[@]}"
        ) 2>&1 | tee "$d/test.log" | colorize
        grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"
        if [[ $kind == realistic ]]; then grep -Fxq 'REALISTIC_ORACLE PASS scenarios=18' "$d/test.log"; else grep -Fxq 'C5_FIXED_ORACLE PASS' "$d/test.log"; fi
      done
    done
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$rep" "$warmup" "$seed" "$slot" "${orders[$slot]}" >> "$RUN/execution-order.tsv"
  done
done
for v in baseline legacy bounded; do sha256sum -c "$RUN/$v-benchmark/binary.sha256"; done
python3 -I "$RUN/summarize.py" "$RUN" | tee "$RUN/analysis.log" | colorize
echo '===== C5-02 DATA COLLECTION PASS =====' | colorize
