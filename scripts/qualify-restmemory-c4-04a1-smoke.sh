#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="${RESTMEMORY_ROOT:-$HOME/MyProjects/Dev-Projects}"
EVID="${RESTMEMORY_EVIDENCE_DIR:-$ROOT/labs/mormot2-labs/build/evidence}"
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"
BASE=4057ba7ec219c60e0e183d0115647e35c4698cb1
FW=2fac4004ed51b94976f04affe6bb9d7043d0605a
LAB=647ded151ef4b427d32a6b883f06b847b87bf088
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
    _fields_=[('name',C.c_char_p),('base',C.c_void_p),('symbol',C.c_void_p),('address',C.c_void_p)]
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
RUN=$(mktemp -d "$EVID/RESTMEMORY-C4-04A1-SMOKE-XXXXXXXX")
W=$(mktemp -d "$ROOT/worktrees/restmemory-profile-XXXXXXXX")
finish() {
  local rc=$?; trap - EXIT; set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if ! tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" || ! sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then rc=1; fi
  if [[ $rc == 0 ]]; then rm -rf -- "$W"; else echo "WORKTREES_RETAINED=$W"; fi
  echo "EXIT=$rc EVIDENCE=$RUN.tar.xz CHECKSUM=$RUN.tar.xz.sha256"; exit "$rc"
}
trap finish EXIT
cp -- "$0" "$RUN/runner.sh"
{ date -Is; uname -a; lscpu; printf 'BASE=%s\nFW=%s\nLAB=%s\n' "$BASE" "$FW" "$LAB"; openssl version; cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true; sha256sum "$FPC_BIN" "$PPC"; } > "$RUN/provenance.log"
git clone --bare --single-branch --branch research/restmemory-c4-04a-profile https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c4-04a https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
for v in clean profile; do
  pin=$BASE; [[ $v == clean ]] || pin=$FW
  git --git-dir="$W/fw.git" worktree add --detach "$W/fw-$v" "$pin"
  git --git-dir="$W/labs.git" worktree add --detach "$W/labs-$v" "$LAB"
  mkdir -p "$W/fw-$v/static/x86_64-linux"
  cp -a "$STATIC/." "$W/fw-$v/static/x86_64-linux/"
  export MORMOT_DIR="$W/fw-$v" LAB_MORMOT_SHA="$pin" LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1
  export LAB_RESTMEMORY_PROFILE=0; [[ $v == clean ]] || export LAB_RESTMEMORY_PROFILE=1
  profiles=(benchmark); [[ $v == clean ]] || profiles+=(debug)
  for p in "${profiles[@]}"; do
    export LAB_BUILD_PROFILE="$p"
    d="$RUN/$v-$p"; mkdir -p "$d"
    echo "===== BUILD $v $p ====="
    (cd "$d"; bash "$W/labs-$v/scripts/build-labs.sh" "$NAME") 2>&1 | tee "$d/build.log"
    bin="$W/labs-$v/build/benchmarks/$NAME/$NAME"
    [[ $p == benchmark ]] || bin="$W/labs-$v/build/labs/$NAME/$NAME"
    sha256sum "$bin" > "$d/binary.sha256"
    ldd "$bin" > "$d/ldd.log"
    if grep -Fq 'not found' "$d/ldd.log"; then cat "$d/ldd.log"; exit 1; fi
    while read -r probe assertions; do
      q="$d/$probe"; mkdir "$q"; args=(); [[ $probe == ordinary ]] || args=("$probe")
      (cd "$q"; HEAPTRC="log=$q/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$q/test.log" 2>&1 || { cat "$q/test.log"; exit 1; }
      grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$q/test.log"
      grep -Fq "NATIVE_RESULT assertions=$assertions failed=0 cases_failed=0" "$q/test.log"
      grep -Fq 'All tests passed successfully.' "$q/test.log"
      if [[ $p == debug ]]; then grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$q/heaptrc.log"; fi
      echo "NATIVE PASS $v $p $probe $assertions"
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
  done
done
for n in 1000 10000 100000; do
  for rep in 0 1 2; do
    variants=(clean profile); [[ $rep != 2 ]] || variants=(profile clean)
    for v in "${variants[@]}"; do
      d="$RUN/bench/$n/$rep/$v"; mkdir -p "$d"
      echo "===== BENCH $n rep=$rep $v ====="
      (cd "$d"; timeout 180 "$W/labs-$v/build/benchmarks/$NAME/$NAME" flush-bench "$n" "$rep") 2>&1 | tee "$d/test.log"
      grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"
      grep -q '^FLUSH_BENCH ' "$d/test.log"
      if [[ $v == profile ]]; then [[ $(grep -c '^RESTMEMORY_PROFILE ' "$d/test.log") == 8 ]]; fi
    done
  done
done
python3 -I - "$RUN" <<'PY'
import sys, statistics, csv
from pathlib import Path
root=Path(sys.argv[1]); rows=[]
for n in (1000,10000,100000):
    for rep in (1,2):
        for line in (root/'bench'/str(n)/str(rep)/'profile'/'test.log').read_text().splitlines():
            if line.startswith('RESTMEMORY_PROFILE '):
                row=dict(x.split('=',1) for x in line.split()[1:]); row['rep']=rep; rows.append(row)
assert len(rows)==48
with (root/'phase-samples.tsv').open('w',newline='') as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0]),delimiter='\t'); w.writeheader(); w.writerows(rows)
phases='admission_wait admission_hold capture_wait discovery batch_setup delete add update finalize publish clear capture_unlock wire_copy send validate cleanup complete_wait complete_hold expected_resize'.split()
for workload in ('insert','sparse-head','sparse-tail','dense','single-first','single-middle','single-last','idle-last'):
    group=[r for r in rows if r['rows']=='100000' and r['workload']==workload]; assert len(group)==2
    print('PROFILE_100K',workload,' '.join(f'{k}={statistics.median(int(r[k+"_us"]) for r in group):g}' for k in phases), 'total='+str(statistics.median(int(r['total_us']) for r in group)))
print('C4-04A1 exploratory smoke: 39 native probes, 13 debug heaps, 18 benchmark processes; 2 measured pairs per size; NOT performance qualification')
PY
echo '===== C4-04A1 SMOKE PASS ====='
