#!/usr/bin/env bash
# One-session comparison: official, C1, C2, C3, C4-01 and C4-02B.
# Immutable framework worktrees; one pinned Lab source; no merges or source edits.
set -Eeuo pipefail

ROOT="${RESTMEMORY_ROOT:-$HOME/MyProjects/Dev-Projects}"
EVID="${RESTMEMORY_EVIDENCE_DIR:-$ROOT/labs/mormot2-labs/build/evidence}"
WTROOT="${RESTMEMORY_WORKTREE_ROOT:-$ROOT/worktrees}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
UNIT=src/orm/mormot.orm.storage.pas
LAB=53e-restmemory-tracking
FRAMEWORK_BRANCH=research/restmemory-c4-02b
LABS_BRANCH=feature/lab-restmemory-c4-02b
LABS=05858a54e9f58eb3ce92b327a66bb7d2e0046190
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"

OFFICIAL=80bfb37efa3dadca3d91ba789af220b55e46dc87
C1=0b6e475c8411e7528cd336cc32c22faa8b68553d
C2=83dcba688640c8632d0f9fa082faab9ed1ce5f8e
C3=e2b75fd6530e1cbe865f0d740ac51875595d7bd0
C4_01=724ad6d540561ebf7f5136f9fc1cbd7041fd6a07
C4_02B=4057ba7ec219c60e0e183d0115647e35c4698cb1
VARIANTS=(official c1 c2 c3 c4_01 c4_02b)

declare -A SHA=(
  [official]="$OFFICIAL" [c1]="$C1" [c2]="$C2"
  [c3]="$C3" [c4_01]="$C4_01" [c4_02b]="$C4_02B"
)
declare -A BLOB=(
  [official]=e68fd81994b651cfa17a28d19fb7f5ee907b70f2
  [c1]=a3be6b4822a47cf6b6a20117a0125552072019b0
  [c2]=de52aef406dc1e6ca006a54eb461497d0513a610
  [c3]=0c2fe911ec00be86a58974a050f9bae614b66fa7
  [c4_01]=81fad3608b057f47b2415cb866b0e97faabfad0e
  [c4_02b]=e997c78c39fafbdb66f9f77303f0a13a23e4b7f3
)

mkdir -p "$EVID" "$WTROOT"
RUN="$(mktemp -d "$EVID/RESTMEMORY-C4-03-UNIFIED-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
W=
RT=
TEE_PID=
stop() { echo "STOP: $*" >&2; exit 1; }
check_hash() { printf '%s  %s\n' "$1" "$2" | sha256sum -c -; }

finish() {
  local rc=$?
  trap - EXIT
  set +e
  if [[ -n "$TEE_PID" ]]; then
    exec 1>&3 2>&4 3>&- 4>&-
    wait "$TEE_PID" || rc=1
  fi
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
     sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    printf '\nEVIDENCE: %s\nCHECKSUM: %s\nEXIT=%s\n' \
      "$RUN.tar.xz" "$RUN.tar.xz.sha256" "$rc"
  else
    rc=1
    echo 'ERROR: evidence packaging failed' >&2
  fi
  if [[ "$rc" == 0 && -n "$W" && -d "$W" ]]; then
    rm -rf -- "$W"
  elif [[ -n "$W" && -d "$W" ]]; then
    printf 'WORKTREES_RETAINED: %s\n' "$W"
  fi
  if [[ -n "$RT" && -d "$RT" ]]; then rm -rf -- "$RT"; fi
  exit "$rc"
}
trap finish EXIT

exec 3>&1 4>&2
exec > >(tee "$RUN/gate.log" >&3) 2>&1
TEE_PID=$!
cp -- "$(realpath -e "$0")" "$RUN/runner.sh"
exec 9>"$WTROOT/restmemory-c4-03-unified.lock"
flock -n 9 || stop 'Another RESTMEMORY unified campaign is active'

export GIT_TERMINAL_PROMPT=0 GIT_PAGER=cat PAGER=cat LC_ALL=C
export FPC_BIN
FPC_BIN="$(command -v "${FPC_BIN:-fpc}")" || stop 'FPC launcher not found'
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || stop 'Expected FPC 3.2.5'
PPC="$("$FPC_BIN" -PB")"
PPC="$(command -v "$PPC")" || stop 'Cannot resolve ppcx64 reported by FPC -PB'
check_hash 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b "$FPC_BIN"
check_hash cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13 "$PPC"

if [[ -n "${RESTMEMORY_SQLITE_LIB_DIR:-}" ]]; then
  export LD_LIBRARY_PATH="$RESTMEMORY_SQLITE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
SQLITE_LIB="$(python3 -I - "$SQLID" <<'PY'
import ctypes as C
import sys
from pathlib import Path
class Info(C.Structure):
    _fields_ = [('name', C.c_char_p), ('base', C.c_void_p),
                ('symbol', C.c_char_p), ('address', C.c_void_p)]
lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_sourceid.restype = C.c_char_p
assert lib.sqlite3_sourceid().decode() == sys.argv[1], 'SQLite source ID mismatch'
fn = C.CDLL(None).dladdr
fn.argtypes = [C.c_void_p, C.POINTER(Info)]
fn.restype = C.c_int
info = Info()
assert fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(info)) and info.name
print(Path(info.name.decode()).resolve(strict=True))
PY
)" || stop 'SQLite loader/source-ID preflight failed'
check_hash 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a "$SQLITE_LIB"

OPENSSL_VERSION="$(openssl version 2>&1)" || stop 'OpenSSL command unavailable'
[[ "$OPENSSL_VERSION" == OpenSSL\ 4.1.1* ]] || stop "Expected OpenSSL 4.1.1, got: $OPENSSL_VERSION"
[[ -d "$STATIC" ]] || stop "Missing static dependency directory: $STATIC"
check_hash 4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592 "$STATIC/sha512-x64sse4.o"
check_hash 62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3 "$STATIC/crc32c64.o"
check_hash 195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5 "$STATIC/libdeflatepas.a"
for obj in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
  [[ -s "$STATIC/$obj" ]] || stop "Missing static object: $STATIC/$obj"
done
for cmd in git python3 timeout flock tar xz ldd; do
  command -v "$cmd" >/dev/null || stop "Required command missing: $cmd"
done
if pgrep -x ppcx64 >/dev/null || pgrep -x lazbuild >/dev/null; then
  stop 'Another FPC/Lazarus build is active; run this campaign alone'
fi

W="$(mktemp -d "$WTROOT/restmemory-c4-03-unified-XXXXXXXX")"
RT="$(mktemp -d /tmp/m2c4u-XXXXXXXX)"
{
  date -Is
  hostname
  uname -a
  lscpu
  uptime
  printf 'FRAMEWORK_BRANCH=%s\nLABS_BRANCH=%s\nLABS_SHA=%s\n' "$FRAMEWORK_BRANCH" "$LABS_BRANCH" "$LABS"
  printf 'OFFICIAL=%s\nC1=%s\nC2=%s\nC3=%s\nC4_01=%s\nC4_02B=%s\n' \
    "$OFFICIAL" "$C1" "$C2" "$C3" "$C4_01" "$C4_02B"
  printf 'WORKTREES=%s\nRUNTIME=%s\nSTATIC=%s\n' "$W" "$RT" "$STATIC"
  printf 'FPC=%s\nPPC=%s\nSQLITE=%s\nOPENSSL=%s\n' "$FPC_BIN" "$PPC" "$SQLITE_LIB" "$OPENSSL_VERSION"
  sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB" \
    "$STATIC/sha512-x64sse4.o" "$STATIC/crc32c64.o" "$STATIC/libdeflatepas.a" \
    "$RUN/runner.sh" "$SCRIPT_DIR/summarize-restmemory-c4-03-unified.py"
  if [[ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]]; then
    printf 'cpu0_governor='
    cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
  fi
  if command -v sensors >/dev/null; then sensors || true; fi
} > "$RUN/provenance.log"

echo '===== CLONE IMMUTABLE SOURCES ====='
git clone --bare --single-branch --branch "$FRAMEWORK_BRANCH" \
  https://github.com/slapshot/mORMot2.git "$W/framework.git"
git clone --bare --single-branch --branch "$LABS_BRANCH" \
  https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
for v in "${VARIANTS[@]}"; do
  git --git-dir="$W/framework.git" cat-file -e "${SHA[$v]}^{commit}" ||
    stop "Missing framework commit for $v"
done
git --git-dir="$W/labs.git" cat-file -e "$LABS^{commit}" || stop 'Pinned Labs commit is missing'

[[ "$(git --git-dir="$W/framework.git" rev-parse "$C1^")" == "$OFFICIAL" ]] || stop 'C1 parent mismatch'
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C2^")" == "$C1" ]] || stop 'C2 parent mismatch'
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C3^")" == "$C2" ]] || stop 'C3 parent mismatch'
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C4_01^")" == "$C3" ]] || stop 'C4-01 parent mismatch'
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C4_02B^")" == "$C4_01" ]] || stop 'C4-02B parent mismatch'
[[ "$(git --git-dir="$W/labs.git" rev-parse "$LABS")" == "$LABS" ]] || stop 'Labs source revision mismatch'
changed="$(git --git-dir="$W/framework.git" diff --name-only "$OFFICIAL" "$C4_02B")"
[[ "$changed" == "$UNIT" ]] || stop "Unexpected framework diff: $changed"
git --git-dir="$W/framework.git" \
  -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol \
  diff --check "$OFFICIAL" "$C4_02B"

for v in "${VARIANTS[@]}"; do
  echo "===== WORKTREE $v ====="
  git --git-dir="$W/framework.git" worktree add --detach "$W/fw-$v" "${SHA[$v]}"
  git --git-dir="$W/labs.git" worktree add --detach "$W/labs-$v" "$LABS"
  [[ "$(git -C "$W/fw-$v" rev-parse HEAD)" == "${SHA[$v]}" ]] || stop "Framework worktree mismatch: $v"
  [[ "$(git -C "$W/labs-$v" rev-parse HEAD)" == "$LABS" ]] || stop "Labs worktree mismatch: $v"
  [[ "$(git hash-object --no-filters "$W/fw-$v/$UNIT")" == "${BLOB[$v]}" ]] ||
    stop "Storage source blob mismatch: $v"
  mkdir -p "$W/fw-$v/static/x86_64-linux"
  cp -a "$STATIC/." "$W/fw-$v/static/x86_64-linux/"
  for obj in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
    cmp "$STATIC/$obj" "$W/fw-$v/static/x86_64-linux/$obj"
  done
  git -C "$W/fw-$v" diff --quiet HEAD -- src || stop "Framework source modified: $v"
  git -C "$W/labs-$v" diff --exit-code HEAD || stop "Labs source modified: $v"
  [[ "$(git hash-object --no-filters "$W/labs-$v/labs/$LAB/main.pas")" == 3cee0cf50d51614224844df5231530e8c16aa1d9 ]] ||
    stop "Lab 53E source blob mismatch: $v"
  [[ "$(git hash-object --no-filters "$W/labs-$v/scripts/build-labs.sh")" == 8a47437f81f35d1ba9f09fd7200ebce2d44f3400 ]] ||
    stop "Lab build script blob mismatch: $v"
  sha256sum "$W/fw-$v/$UNIT" "$W/labs-$v/labs/$LAB/main.pas"     "$W/labs-$v/scripts/build-labs.sh" >> "$RUN/provenance.log"
done

export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl
printf 'variant\tprofile\tprobe\tassertions\tfailed\texit\theap\tverdict\n' > "$RUN/native-results.tsv"
BAD=0
run_probe() {
  local variant="$1" profile="$2" probe="$3" expected="$4" bin="$5"
  local d="$RUN/native/$variant/$profile/$probe"
  local rc=0 heap=NA verdict=FAIL observed=-1 failed=-1
  local -a args=() summaries=()
  mkdir -p "$d"
  [[ "$probe" == ordinary ]] || args=("$probe")
  if [[ "$profile" == debug ]]; then
    (cd "$d"; HEAPTRC="log=$d/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
    heap=FAIL
    if [[ -f "$d/heaptrc.log" ]] &&
       grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then
      heap=PASS
    fi
  else
    (cd "$d"; timeout 180 "$bin" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
  fi
  mapfile -t summaries < <(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)
  if [[ ${#summaries[@]} == 1 && "${summaries[0]}" =~ assertions=([0-9]+)\ failed=([0-9]+) ]]; then
    observed="${BASH_REMATCH[1]}"
    failed="${BASH_REMATCH[2]}"
  fi
  if [[ "$rc" == 0 && ${#summaries[@]} == 1 &&
        "${summaries[0]}" == "NATIVE_RESULT assertions=$expected failed=0 cases_failed=0" &&
        "$heap" != FAIL ]] &&
     grep -Fq 'All tests passed successfully.' "$d/test.log" &&
     grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"; then
    verdict=PASS
  else
    BAD=1
    tail -n 35 "$d/test.log"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$variant" "$profile" "$probe" "$observed" "$failed" "$rc" "$heap" "$verdict" \
    >> "$RUN/native-results.tsv"
  echo "$variant / $profile / $probe: $verdict ($observed/$expected)"
}

echo '===== C1+ NATIVE TRACKING / LIFECYCLE GATES ====='
for v in c1 c2 c3 c4_01 c4_02b; do
  export MORMOT_DIR="$W/fw-$v" LAB_MORMOT_SHA="${SHA[$v]}"
  LABROOT="$W/labs-$v"
  for profile in debug benchmark; do
    export LAB_BUILD_PROFILE="$profile" LAB_RESTMEMORY_C1=1
    d="$RUN/build-lab-$v-$profile"
    mkdir -p "$d/compiler-cwd"
    echo "===== BUILD LAB 53E $v $profile (C1 API enabled) ====="
    (cd "$d/compiler-cwd"; bash "$LABROOT/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1 ||
      { tail -n 80 "$d/build.log"; stop "Lab build failed: $v/$profile"; }
    if [[ "$profile" == debug ]]; then
      bin="$LABROOT/build/labs/$LAB/$LAB"
    else
      bin="$LABROOT/build/benchmarks/$LAB/$LAB"
    fi
    [[ -x "$bin" ]] || stop "Missing Lab 53E binary: $v/$profile"
    sha256sum "$bin" > "$d/binary.sha256"
    ldd "$bin" > "$d/ldd.log"
    if grep -Fq 'not found' "$d/ldd.log"; then
      cat "$d/ldd.log"
      stop "Unresolved runtime library: $v/$profile"
    fi
    while read -r probe expected; do
      run_probe "$v" "$profile" "$probe" "$expected" "$bin"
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
    sha256sum -c "$d/binary.sha256"
  done
done

python3 -I - "$RUN/native-results.tsv" <<'PY'
import csv
import sys
with open(sys.argv[1], newline='') as f:
    rows = list(csv.DictReader(f, delimiter='\t'))
variants = ('c1', 'c2', 'c3', 'c4_01', 'c4_02b')
assert len(rows) == 130, len(rows)
for variant in variants:
    for profile in ('debug', 'benchmark'):
        group = [r for r in rows if r['variant'] == variant and r['profile'] == profile]
        assert len(group) == 13, (variant, profile, len(group))
        assert len({r['probe'] for r in group}) == 13
        assert sum(int(r['assertions']) for r in group) == 427
        assert all(r['verdict'] == 'PASS' and r['failed'] == '0' and r['exit'] == '0'
                   for r in group)
        if profile == 'debug':
            assert all(r['heap'] == 'PASS' for r in group)
        else:
            assert all(r['heap'] == 'NA' for r in group)
print('LAB NATIVE GATE PASS: 4270/4270 assertions; 130 executions; 65 debug HeapTrc reports')
PY
(( BAD == 0 )) || stop 'One or more Lab 53E native probes failed'

echo '===== OFFICIAL HEADLESS SUITE: ALL SIX REVISIONS ====='
printf 'variant\tgroups\tassertions\tfailed\texit\tverdict\n' > "$RUN/official-suite.tsv"
for v in "${VARIANTS[@]}"; do
  FW="$W/fw-$v"
  SRC="$FW/src"
  BIN="$RT/$v"
  mkdir -p "$BIN/lib" "$BIN/data" "$RT/tmp/$v"
  UNITS="$SRC/app;$SRC/core;$SRC/crypt;$SRC/db;$SRC/lib;$SRC/net;$SRC/orm;$SRC/rest;$SRC/soa;$SRC/script;$SRC/misc;$SRC/tools/mget;$SRC/tools/ecc;$SRC/tools/jop"
  INCLUDES="$SRC;$SRC/core;$SRC/net"
  echo "===== BUILD OFFICIAL SUITE $v ====="
  if "$FPC_BIN" -MDelphi -Sci -Ci -g -gl -gw2 -Xg \
    -k'-rpath=$ORIGIN' -k"-L$BIN" \
    -Tlinux -Px86_64 \
    -O3 -dFPC_NO_DEFAULT_MEMORYMANAGER -dFPC_X64MM \
    -dFPCMM_SERVER -dFPCMM_REPORTMEMORYLEAKS -dNOSQLITE3STATIC \
    -CX -XX -veiq -v-n-h- \
    -vm11047,6058,6018,5093,5092,5091,5060,5058,5057,5044,5028,5024,5023,4082,4081,4079,4056,4055,3175,3177,3187,3124,3123,5059,5033,5036,5043,5037,5089,5090 \
    -Fi"$INCLUDES" -Fu"$UNITS" \
    -Fl"$FW/static/x86_64-linux" \
    -FU"$BIN/lib" -FE"$BIN" -o"$BIN/mormot2tests" \
    -B -Se1 "$FW/test/mormot2tests.dpr" \
    2>&1 | tee "$RUN/official-$v-build.log"; then
    :
  else
    rc=${PIPESTATUS[0]}
    stop "Official suite build failed for $v (exit $rc)"
  fi
  sha256sum "$BIN/mormot2tests" > "$RUN/official-$v-binary.sha256"
  ldd "$BIN/mormot2tests" > "$RUN/official-$v-ldd.log"
  if grep -Fq 'not found' "$RUN/official-$v-ldd.log"; then
    cat "$RUN/official-$v-ldd.log"
    stop "Unresolved official-suite runtime library: $v"
  fi
  echo "===== RUN OFFICIAL SUITE $v ====="
  if (
    cd "$BIN"
    export TMPDIR="$RT/tmp/$v"
    timeout 900 ./mormot2tests --nontp --fullthreads
  ) 2>&1 | tee "$RUN/official-$v-test.log"; then
    rc=0
  else
    rc=${PIPESTATUS[0]}
  fi
  printf '%s\n' "$rc" > "$RUN/official-$v-exit.txt"
  [[ "$rc" == 0 ]] || stop "Official headless suite failed for $v (exit $rc)"
  grep -Fq 'OpenSSL 4.1.1' "$RUN/official-$v-test.log" || stop "OpenSSL version not reported for $v"
  grep -Fq '3.54.1' "$RUN/official-$v-test.log" || stop "SQLite version not reported for $v"
  grep -Fq '! All tests passed successfully.' "$RUN/official-$v-test.log" ||
    stop "Official suite success terminator missing for $v"
  sha256sum -c "$RUN/official-$v-binary.sha256"
done

python3 -I - "$RUN" <<'PY'
import csv
import re
import sys
from pathlib import Path
root = Path(sys.argv[1])
variants = ('official', 'c1', 'c2', 'c3', 'c4_01', 'c4_02b')
reference_names = None
rows = []
def number(value):
    return int(re.sub(r'\D', '', value))
for variant in variants:
    text = (root / f'official-{variant}-test.log').read_text(errors='replace')
    groups = re.findall(
        r'Total failed:\s*([\d][\d, .\'\u00a0]*)\s*/\s*([\d][\d, .\'\u00a0]*)\s*-\s*(.+?)\s+(PASSED|FAILED)',
        text)
    overall = re.findall(
        r'Total assertions failed for all test suits:\s*([\d][\d, .\'\u00a0]*)\s*/\s*([\d][\d, .\'\u00a0]*)',
        text)
    assert len(groups) == 21, (variant, len(groups))
    assert len(overall) == 1, (variant, len(overall))
    names = [name.strip() for _, _, name, _ in groups]
    if reference_names is None:
        reference_names = names
    else:
        assert names == reference_names, f'{variant}: official test groups differ'
    group_failed = sum(number(failed) for failed, _, _, _ in groups)
    group_assertions = sum(number(assertions) for _, assertions, _, _ in groups)
    failed, assertions = map(number, overall[0])
    assert all(number(f) == 0 and status == 'PASSED' for f, _, _, status in groups), variant
    assert group_failed == failed and group_assertions == assertions, variant
    assert failed == 0 and assertions > 0, variant
    assert (root / f'official-{variant}-exit.txt').read_text().strip() == '0'
    rows.append((variant, 21, assertions, failed, 0, 'PASS'))
with (root / 'official-suite.tsv').open('a', newline='') as f:
    w = csv.writer(f, delimiter='\t', lineterminator='\n')
    w.writerows(rows)
print('OFFICIAL HEADLESS GATE PASS: all six revisions, 21 groups each, zero failures')
for variant, groups, assertions, failed, exit_code, verdict in rows:
    print(f'{variant}: {assertions:,} assertions; {groups} groups; failed={failed}')
PY
cat "$RUN/official-suite.tsv"

echo '===== BUILD IDENTICAL O2 PERFORMANCE BINARIES ====='
for v in "${VARIANTS[@]}"; do
  FW="$W/fw-$v"
  LABROOT="$W/labs-$v"
  export MORMOT_DIR="$FW" LAB_MORMOT_SHA="${SHA[$v]}"
  export LAB_BUILD_PROFILE=benchmark LAB_RESTMEMORY_C1=0
  d="$RUN/build-benchmark-$v"
  mkdir -p "$d/compiler-cwd"
  echo "===== BUILD BENCHMARK $v (C1 API define OFF for every variant) ====="
  (cd "$d/compiler-cwd"; bash "$LABROOT/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1 ||
    { tail -n 100 "$d/build.log"; stop "Performance build failed: $v"; }
  bin="$LABROOT/build/benchmarks/$LAB/$LAB"
  [[ -x "$bin" ]] || stop "Missing performance binary: $v"
  sha256sum "$bin" > "$d/binary.sha256"
  ldd "$bin" > "$d/ldd.log"
  if grep -Fq 'not found' "$d/ldd.log"; then
    cat "$d/ldd.log"
    stop "Unresolved performance runtime library: $v"
  fi
  sha256sum -c "$d/binary.sha256"
done

printf 'rows\trepetition\tposition_order\tschedule_index\tvariant_order\tvariant\n' \
  > "$RUN/execution-order.tsv"
run_sample() {
  local variant="$1" rows="$2" rep="$3" position_order="$4"
  local LABROOT="$W/labs-$variant"
  local bin="$LABROOT/build/benchmarks/$LAB/$LAB"
  local d="$RUN/bench/$variant/$rows/$rep"
  local rc=0
  mkdir -p "$d"
  printf '\n===== BENCH %s rows=%s repetition=%s position_order=%s%s =====\n' \
    "$variant" "$rows" "$rep" "$position_order" \
    "$([[ "$rep" == 0 ]] && echo ' WARMUP' || true)"
  if (cd "$d" && timeout 300 "$bin" flush-bench "$rows" "$position_order") \
       2>&1 | tee "$d/test.log"; then
    rc=0
  else
    rc=${PIPESTATUS[0]}
  fi
  [[ "$rc" == 0 ]] || stop "Benchmark failed: $variant/$rows/$rep (exit $rc)"
  grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log" ||
    stop "SQLite source ID mismatch: $variant/$rows/$rep"
  [[ "$(grep -c '^FLUSH_BENCH ' "$d/test.log")" == 1 ]] ||
    stop "Expected one FLUSH_BENCH row: $variant/$rows/$rep"
  [[ "$(grep -c '^FLUSH_POSITION_BENCH ' "$d/test.log")" == 1 ]] ||
    stop "Expected one FLUSH_POSITION_BENCH row: $variant/$rows/$rep"
  [[ "$(grep -c '^FLUSH_ORDER ' "$d/test.log")" == 1 ]] ||
    stop "Expected one FLUSH_ORDER row: $variant/$rows/$rep"
  grep -Eq "^FLUSH_ORDER order=$position_order " "$d/test.log" ||
    stop "Position-order mismatch: $variant/$rows/$rep"
  grep -E '^(FLUSH_BENCH|FLUSH_POSITION_BENCH|FLUSH_ORDER) ' "$d/test.log"
}

ORDERS=(
  'official c1 c2 c3 c4_01 c4_02b'
  'c1 c2 c3 c4_01 c4_02b official'
  'c2 c3 c4_01 c4_02b official c1'
  'c3 c4_01 c4_02b official c1 c2'
  'c4_01 c4_02b official c1 c2 c3'
  'c4_02b official c1 c2 c3 c4_01'
  'c4_02b c4_01 c3 c2 c1 official'
  'c4_01 c3 c2 c1 official c4_02b'
  'c3 c2 c1 official c4_02b c4_01'
  'c2 c1 official c4_02b c4_01 c3'
  'c1 official c4_02b c4_01 c3 c2'
  'official c4_02b c4_01 c3 c2 c1'
)

echo '===== SIX-WAY PAIRED PERFORMANCE CAMPAIGN ====='
echo 'Sizes: 1k / 10k / 100k; one warmup block + 24 matched blocks per size.'
echo 'Six variants per block; 12 balanced execution orders, each repeated twice.'
echo 'Position phase order independently balanced across six permutations.'
for rows in 1000 10000 100000; do
  for rep in $(seq 0 24); do
    if (( rep == 0 )); then
      position_order=0
      schedule_index=warmup
      order_variants=(official c1 c2 c3 c4_01 c4_02b)
    else
      cycle=$(((rep - 1) / 12))
      position_order=$(((rep - 1 + cycle * 2) % 6))
      schedule_index=$(((rep - 1) % 12))
      read -r -a order_variants <<< "${ORDERS[$schedule_index]}"
    fi
    variant_order="$(printf '%s ' "${order_variants[@]}")"
    variant_order="${variant_order% }"
    for variant in "${order_variants[@]}"; do
      run_sample "$variant" "$rows" "$rep" "$position_order"
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$rows" "$rep" "$position_order" "$schedule_index" \
        "$variant_order" "$variant" >> "$RUN/execution-order.tsv"
    done
  done
done

python3 -I "$SCRIPT_DIR/summarize-restmemory-c4-03-unified.py" "$RUN" "$SQLID"
for v in "${VARIANTS[@]}"; do
  sha256sum -c "$RUN/build-benchmark-$v/binary.sha256"
done
if command -v sensors >/dev/null; then sensors > "$RUN/temperature-after.txt" || true; fi

echo '===== RESTMEMORY SIX-WAY CAMPAIGN COMPLETE ====='
echo "NATIVE: $RUN/native-results.tsv"
echo "OFFICIAL: $RUN/official-suite.tsv"
echo "BENCHMARK SAMPLES: $RUN/samples.tsv"
echo "PAIRWISE SUMMARY: $RUN/pairwise.tsv"
echo 'No framework branch, upstream branch, Labs dev or main was modified.'
