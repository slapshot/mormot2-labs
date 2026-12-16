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
FINAL=ceb984d9114fe0e8931b49f7ce7d32d8497b179f
LAB=cfe442bca48a695571a8f29734ca2ce75be3622e
PROTOCOL=4e72bf9364dfab9a835e7c187058db0e2711b6bd
UNIT=src/orm/mormot.orm.storage.pas
CPU=2
stop() { echo "STOP: $*" >&2; exit 1; }
[[ $# == 1 ]] || stop 'Use --correctness-only or --with-c5-04'
case "$1" in
  --correctness-only) FULL=0 ;;
  --with-c5-04) FULL=1 ;;
  *) stop 'Use --correctness-only or --with-c5-04' ;;
esac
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
RUN=$(mktemp -d "$EVID/RESTMEMORY-C5-03-XXXXXXXX")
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
  if [[ $rc == 0 && -n "$W" && "$W" == "$ROOT/worktrees/restmemory-c503-"???????? ]]; then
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
W=$(mktemp -d "$ROOT/worktrees/restmemory-c503-XXXXXXXX")
RT=$(mktemp -d /tmp/m2c5-XXXXXXXX)
cp -- "$0" "$RUN/runner.sh"
{
  date -Is; uname -a; lscpu; openssl version; python3 -V
  if command -v lazbuild >/dev/null; then lazbuild --version; fi
  printf '%s\n' "OFFICIAL=$OFFICIAL" "BASE=$BASE" "LEGACY=$LEGACY" "BOUNDED=$BOUNDED" \
    "FINAL=$FINAL" "LAB=$LAB" "PROTOCOL=$PROTOCOL" "FULL=$FULL" "BENCH_CPU=$CPU" "MM=rtl"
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
git clone --bare --single-branch --branch research/restmemory-c5-03 https://github.com/slapshot/mORMot2.git "$W/fw.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c5-03 https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
fwgit() { git --git-dir="$W/fw.git" "$@"; }
labgit() { git --git-dir="$W/labs.git" "$@"; }
[[ "$(fwgit diff --name-only "$OFFICIAL" "$FINAL")" == "$UNIT" ]] || stop 'Unexpected framework scope'
fwgit -c core.whitespace=cr-at-eol diff --check "$BOUNDED" "$FINAL"
fwgit log --format='%H %s' "$BOUNDED..$FINAL" > "$RUN/framework.log"
labgit show "$PROTOCOL:scripts/qualify-restmemory-c5-04.py" > "$RUN/analyze.py"
labgit show "$PROTOCOL:docs/evidence/2026-12-16-restmemory-c5-04-protocol.md" > "$RUN/protocol.md"
labgit show "$LAB:scripts/selection-restmemory-c5-02.py" > "$RUN/selection.py"
check 020a5dabd0f8b62079ec53682fc23d2a31be682529b4488f09cb04ac9ca76189 "$RUN/analyze.py"
check db82849bcc8659772a20ece47e8dbd22da6554788b0550a1694c69353609c336 "$RUN/selection.py"
python3 -I -B "$RUN/analyze.py" --plan > "$RUN/plan.tsv"
[[ $(wc -l < "$RUN/plan.tsv") == 124 ]] || stop 'Incomplete design'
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
checkout_framework hardened "$FINAL" c42aa5dcf6b80eac7d79449b42c8f5d2a7eb2a8a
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
printf 'profile\tmode\tprobe\tresult\n' > "$RUN/native.tsv"
for profile in benchmark debug; do
  extra=1
  if [[ $profile == debug ]]; then extra=faults; fi
  build_lab native hardened "$FINAL" "$profile" 1 "$extra"
  for mode in 0 1; do
    while read -r probe assertions; do
      native_probe "$probe" "$assertions"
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
    if [[ $mode == 1 ]]; then
      native_probe c5-index 103
      native_probe c5-crossover 9
    fi
    native_probe c5-hardening '[1-9][0-9]{3,}'
  done
  sha256sum -c "$d/binary.sha256"
done
[[ $(wc -l < "$RUN/native.tsv") == 61 ]] || stop 'Incomplete native probe matrix'
checkout_framework official "$OFFICIAL" e68fd81994b651cfa17a28d19fb7f5ee907b70f2
for path in test/mormot2tests.dpr test/test.orm.sqlite3.pas test/test.orm.threads.pas; do
  cmp "$W/official/$path" "$W/hardened/$path"
  sha256sum "$W/official/$path" >> "$RUN/provenance.log"
done
# Same official tests and RTL allocator on both revisions. Short Unix socket paths.
UNITS=
INCLUDES=
SUPPRESS_WARN='-vm11047,6058,6018,5093,5092,5091,5060,5058,5057,5044,5028,5024,5023,4082,4081,4079,4056,4055,3175,3177,3187,3124,3123,5059,5033,5036,5043,5037,5089,5090'
printf 'variant\tgroups\tassertions\tfailed\texit\tverdict\n' > "$RUN/results.tsv"

for variant in official hardened; do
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
    timeout 900 ./mormot2tests --nontp --fullthreads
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
import csv
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
rows = []
reference_group_names = None
for variant in ("official", "hardened"):
    text = (root / f"{variant}-test.log").read_text(errors="replace")
    groups = re.findall(
        r"Total failed:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)\s*-\s*(.+?)\s+(PASSED|FAILED)",
        text)
    overall = re.findall(
        r"Total assertions failed for all test suits:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)",
        text)
    if len(overall) != 1:
        raise SystemExit(f"{variant}: expected one overall summary, found {len(overall)}")
    if len(groups) != 21:
        raise SystemExit(f"{variant}: expected 21 group summaries, found {len(groups)}")
    def number(value):
        return int(re.sub(r"\D", "", value))
    group_names = [name.strip() for _, _, name, _ in groups]
    if reference_group_names is None:
        reference_group_names = group_names
    elif group_names != reference_group_names:
        raise SystemExit(f"{variant}: test group names differ from official baseline")
    group_failed = sum(number(failed) for failed, _, _, _ in groups)
    group_assertions = sum(number(assertions) for _, assertions, _, _ in groups)
    overall_failed, overall_assertions = map(number, overall[0])
    if any(number(failed) != 0 or status != "PASSED"
           for failed, _, _, status in groups):
        raise SystemExit(f"{variant}: one or more test groups failed")
    if group_failed != overall_failed or group_assertions != overall_assertions:
        raise SystemExit(f"{variant}: group totals do not reconcile with overall summary")
    if overall_failed != 0 or overall_assertions <= 0:
        raise SystemExit(f"{variant}: nonzero failures or zero assertions")
    if "! All tests passed successfully." not in text:
        raise SystemExit(f"{variant}: success terminator missing")
    rows.append({
        "variant": variant,
        "groups": len(groups),
        "assertions": overall_assertions,
        "failed": overall_failed,
        "exit": int((root / f"{variant}-exit.txt").read_text().strip()),
        "verdict": "PASS",
    })

with (root / "results.tsv").open("a", newline="") as f:
    w = csv.DictWriter(f, fieldnames=rows[0].keys(), delimiter="\t")
    w.writerows(rows)

assert all(row["exit"] == 0 and row["failed"] == 0 for row in rows)
print("C5-03 OFFICIAL HEADLESS GATE PASS")
for row in rows:
    print(f'{row["variant"]}: {row["assertions"]:,} assertions; '
          f'{row["groups"]} groups; {row["failed"]} failed')
PY

cat "$RUN/results.tsv"
echo '===== C5-03 CORRECTNESS GATE PASS =====' | tee "$RUN/c5-03.verdict" | colorize
if (( ! FULL )); then exit 0; fi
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
check_large_memory
# Dedicated timing binaries. Disabled and indexed share the same final executable.
for v in baseline legacy bounded final; do
  c5=1
  case "$v" in
    baseline) pin=$BASE; c5=0; blob=e997c78c39fafbdb66f9f77303f0a13a23e4b7f3 ;;
    legacy) pin=$LEGACY; blob=60f77aba94912c556ac66979bb2b86e96d068f44 ;;
    bounded) pin=$BOUNDED; blob=4255293326f424024b24244dcfb9e34266cc2ec3 ;;
    final) pin=$FINAL; blob=c42aa5dcf6b80eac7d79449b42c8f5d2a7eb2a8a ;;
  esac
  checkout_framework "timing-$v" "$pin" "$blob"
  checkout_lab "$v"
  build_lab "$v" "timing-$v" "$pin" benchmark "$c5" 0
done
head -n 1 "$RUN/plan.tsv" > "$RUN/execution-order.tsv"
{
  read -r header <&7
  while IFS=$'\t' read -r n rep warmup seed slot order <&7; do
    read -r -a variants <<< "$order"
    for v in "${variants[@]}"; do
      build=$v; mode=1
      case "$v" in
        baseline) mode=0 ;;
        disabled) build=final; mode=0 ;;
        indexed) build=final ;;
      esac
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
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$rep" "$warmup" "$seed" "$slot" "$order" >> "$RUN/execution-order.tsv"
  done
} 7< "$RUN/plan.tsv"
cmp "$RUN/plan.tsv" "$RUN/execution-order.tsv"
for v in baseline legacy bounded final; do sha256sum -c "$RUN/$v-benchmark/binary.sha256"; done
run_analysis() {
  local log=$1 rc=0
  python3 -I -B "$RUN/analyze.py" "$RUN" > "$log" 2>&1 || rc=$?
  cat "$log" | colorize
  [[ $rc == 0 || $rc == 3 ]] || stop "Invalid analysis $rc"
  analysis_status=$rc
}
run_analysis "$RUN/analysis.log"
first_status=$analysis_status
reports=(observations paired-deltas summary index-states acceptance)
for report in "${reports[@]}"; do
  (cd "$RUN"; sha256sum "$report.tsv") >> "$RUN/reports.sha256"
done
run_analysis "$RUN/replay.log"
[[ $analysis_status == "$first_status" ]] || stop 'Inconsistent verdict'
(cd "$RUN"; sha256sum -c reports.sha256)
if (( analysis_status == 3 )); then
  echo 'C5-04 NOT_QUALIFIED' | tee "$RUN/c5-04.verdict" | colorize
  exit 3
fi
echo 'C5-04 ENGINEERING BUDGETS PASS - inspect stability before interpretation' | tee "$RUN/c5-04.verdict" | colorize
