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
    else if (l ~ /===== bench|^phase_100k|^overhead|^restmemory_profile|^realistic_bench|^realistic_delta/) c="36"
    else if (l ~ /note:|hint:/) c="90"
    if (c!="") printf "\033[%sm%s\033[0m\n",c,$0; else print; fflush()
  }'
}
ROOT="${RESTMEMORY_ROOT:-$HOME/MyProjects/Dev-Projects}"
EVID="${RESTMEMORY_EVIDENCE_DIR:-$ROOT/labs/mormot2-labs/build/evidence}"
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"
OFFICIAL=80bfb37efa3dadca3d91ba789af220b55e46dc87
C4_01=724ad6d540561ebf7f5136f9fc1cbd7041fd6a07
C4_02B=4057ba7ec219c60e0e183d0115647e35c4698cb1
LAB=0f1af10a1ea81e422b0b31226bca12774e68b5ef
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
RUN=$(mktemp -d "$EVID/RESTMEMORY-C4-04B-XXXXXXXX")
W=$(mktemp -d "$ROOT/worktrees/restmemory-realistic-XXXXXXXX")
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
{ date -Is; uname -a; lscpu; printf 'OFFICIAL=%s\nC4_01=%s\nC4_02B=%s\nLAB=%s\nLARGE=%s\n' "$OFFICIAL" "$C4_01" "$C4_02B" "$LAB" "$LARGE"; openssl version; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true; sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB"; printf 'BENCH_CPU=%s\n' "$CPU"; taskset -pc $$; for f in thread_siblings_list core_id physical_package_id; do printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/topology/$f"; done; for f in scaling_driver scaling_governor scaling_min_freq scaling_max_freq; do printf '%s=' "$f"; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/$f" 2>/dev/null || true; done; } > "$RUN/provenance.log"
git clone --bare --single-branch --branch research/restmemory-c4-02b https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c4-04b https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
ANALYZER=d4938bb8a637e7f5d4e50f1d0d1f1c014ac45b9e
ANALYZER_BLOB=65850b37e43e5fc3fc60f0d4ff47e1e29811ef23
git --git-dir="$W/labs.git" show "$ANALYZER:scripts/summarize-restmemory-c4-04b.py" > "$RUN/summarize.py"
[[ "$(git hash-object "$RUN/summarize.py")" == "$ANALYZER_BLOB" ]]
sha256sum "$RUN/summarize.py" >> "$RUN/provenance.log"
python3 -I - "$RUN/summarize.py" <<'PYCHECK'
import sys
from pathlib import Path
p=Path(sys.argv[1]); compile(p.read_bytes(), str(p), "exec")
PYCHECK
for v in official c4_01 c4_02b; do
  case "$v" in
    official) pin=$OFFICIAL; blob=e68fd81994b651cfa17a28d19fb7f5ee907b70f2;;
    c4_01) pin=$C4_01; blob=81fad3608b057f47b2415cb866b0e97faabfad0e;;
    c4_02b) pin=$C4_02B; blob=e997c78c39fafbdb66f9f77303f0a13a23e4b7f3;;
  esac
  git --git-dir="$W/fw.git" worktree add --detach "$W/fw-$v" "$pin"
  git --git-dir="$W/labs.git" worktree add --detach "$W/labs-$v" "$LAB"
  [[ "$(git hash-object --no-filters "$W/fw-$v/src/orm/mormot.orm.storage.pas")" == "$blob" ]]
  [[ "$(git hash-object --no-filters "$W/labs-$v/labs/$NAME/main.pas")" == 5f402c6586c18cbfb31c5a3da700c0dae0954eb9 ]]
  mkdir -p "$W/fw-$v/static/x86_64-linux"
  cp -a "$STATIC/." "$W/fw-$v/static/x86_64-linux/"
  export MORMOT_DIR="$W/fw-$v" LAB_MORMOT_SHA="$pin" LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1
  export LAB_RESTMEMORY_PROFILE=0
  if [[ $v == official ]]; then export LAB_RESTMEMORY_C1=0; fi
  profiles=(benchmark); if [[ $v == c4_02b ]]; then profiles+=(debug); fi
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
    if [[ $v == official ]]; then continue; fi
    while read -r probe assertions; do
      q="$d/$probe"; mkdir "$q"; args=(); [[ $probe == ordinary ]] || args=("$probe")
      (cd "$q"; HEAPTRC="log=$q/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$q/test.log" 2>&1 || { cat "$q/test.log"; exit 1; }
      grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
      grep -Fq "NATIVE_RESULT assertions=$assertions failed=0 cases_failed=0" "$q/test.log"
      grep -Fq 'All tests passed successfully.' "$q/test.log"
      if [[ $p == debug ]]; then grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; fi
      echo "NATIVE PASS $v $p $probe $assertions" | colorize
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
    if [[ $p == debug ]]; then
      q="$d/realistic-smoke"; mkdir "$q"
      (cd "$q"; HEAPTRC="log=$q/heaptrc.log" timeout 300 "$bin" realistic-bench 10000 202612 0) 2>&1 | tee "$q/test.log" | colorize
      grep -Fxq 'REALISTIC_ORACLE PASS scenarios=12' "$q/test.log"
      grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"
      echo 'NATIVE PASS realistic debug oracle and heap' | colorize
    fi
  done
done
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
sizes=(10000 100000); measured=12
if [[ $LARGE == 1 ]]; then sizes=(1000000); measured=6; check_large_memory; fi
orders=('official c4_01 c4_02b' 'official c4_02b c4_01' 'c4_01 official c4_02b' 'c4_01 c4_02b official' 'c4_02b official c4_01' 'c4_02b c4_01 official')
printf 'rows\trep\twarmup\tseed\tslot\torder\n' > "$RUN/execution-order.tsv"
for n in "${sizes[@]}"; do
  for ((rep=0; rep<=measured; rep++)); do
    seed=$((202612+rep))
    if (( rep == 0 )); then warmup=1; slot=0; sequence=0; else warmup=0; slot=$((rep-1)); sequence=$(( (rep-1)%6 )); fi
    read -r -a variants <<< "${orders[$sequence]}"
    for v in "${variants[@]}"; do
      d="$RUN/bench/$n/$rep/$v"; mkdir -p "$d"
      echo "===== BENCH $n rep=$rep warmup=$warmup slot=$slot $v =====" | colorize
      { date -Is; cat /proc/loadavg; grep -E '^MemAvailable:|^SwapFree:' /proc/meminfo; grep "^cpu$CPU " /proc/stat; cat "/sys/devices/system/cpu/cpu$CPU/cpufreq/scaling_cur_freq" 2>/dev/null || true; } > "$d/environment.log"
      if [[ $LARGE == 1 ]]; then check_large_memory; fi
      (
        cd "$d"
        if [[ $LARGE == 1 ]]; then ulimit -v 4194304; fi
        taskset -c "$CPU" timeout 1800 "$W/labs-$v/build/benchmarks/$NAME/$NAME" realistic-bench "$n" "$seed" "$slot"
      ) 2>&1 | tee "$d/test.log" | colorize
      grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"
      grep -Fxq 'REALISTIC_ORACLE PASS scenarios=12' "$d/test.log"
      [[ $(grep -c '^REALISTIC_BENCH ' "$d/test.log") == 12 ]]
      echo "NATIVE PASS realistic $n $rep $v" | colorize
    done
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$rep" "$warmup" "$seed" "$slot" "${orders[$sequence]}" >> "$RUN/execution-order.tsv"
  done
done
for v in official c4_01 c4_02b; do sha256sum -c "$RUN/$v-benchmark/binary.sha256"; done
python3 -I "$RUN/summarize.py" "$RUN" | tee "$RUN/analysis.log" | colorize
echo '===== C4-04B DATA COLLECTION PASS =====' | colorize
