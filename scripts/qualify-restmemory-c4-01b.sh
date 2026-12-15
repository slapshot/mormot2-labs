#!/usr/bin/env bash
# C3/C4 native edge and lifecycle comparison. No benchmark or framework change.
set -Eeuo pipefail
ROOT="$HOME/MyProjects/Dev-Projects"
EVID="$ROOT/labs/mormot2-labs/build/evidence"
WTROOT="$ROOT/worktrees"
C3=e2b75fd6530e1cbe865f0d740ac51875595d7bd0
C4=724ad6d540561ebf7f5136f9fc1cbd7041fd6a07
LABS=594d6a380ba9034102ed0a6c87d2528f112b4c0b
UNIT=src/orm/mormot.orm.storage.pas
LAB=53e-restmemory-tracking
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"
mkdir -p "$EVID" "$WTROOT"
RUN="$(mktemp -d "$EVID/RESTMEMORY-C4-01B-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
TEE_PID=
finish() {
  local rc=$?; trap - EXIT; set +e
  if [[ -n "$TEE_PID" ]]; then
    exec 1>&3 2>&4 3>&- 4>&-
    wait "$TEE_PID" || rc=1
  fi
  echo "$rc" > "$RUN/gate-exit.txt"
  if tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" && sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    printf '\nEVIDENCE: %s\nCHECKSUM: %s\nEXIT=%s\n' "$RUN.tar.xz" "$RUN.tar.xz.sha256" "$rc"
  else
    rc=1; echo 'ERROR: evidence packaging failed' >&2
  fi
  exit "$rc"
}
trap finish EXIT
exec 3>&1 4>&2
exec > >(tee "$RUN/gate.log" >&3) 2>&1
TEE_PID=$!
cp -- "$0" "$RUN/runner.sh"
exec 9>"$WTROOT/restmemory-c4-01b.lock"; flock -n 9
export GIT_PAGER=cat PAGER=cat
export FPC_BIN; FPC_BIN="$(command -v "${FPC_BIN:-fpc}")" || { echo "STOP: FPC launcher not found" >&2; exit 1; }
export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1
check_hash() { printf '%s  %s\n' "$1" "$2" | sha256sum -c -; }
stop() { echo "STOP: $*" >&2; exit 1; }
echo '===== C4-01B PREFLIGHT ====='
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]]
check_hash 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b "$FPC_BIN"
PPC="$("$FPC_BIN" -PB)"
PPC="$(command -v "$PPC")" || stop 'Cannot resolve ppcx64 reported by FPC -PB'
check_hash cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13 "$PPC"
SQLITE_LIB="$(python3 -I - "$SQLID" <<'PY'
import ctypes as C, sys
from pathlib import Path
class Info(C.Structure):
    _fields_ = [('name', C.c_char_p), ('base', C.c_void_p), ('symbol', C.c_char_p), ('address', C.c_void_p)]
lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_sourceid.restype = C.c_char_p
assert lib.sqlite3_sourceid().decode() == sys.argv[1], 'SQLite source ID mismatch'
fn = C.CDLL(None).dladdr
fn.argtypes = [C.c_void_p, C.POINTER(Info)]
fn.restype = C.c_int
i = Info()
assert fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(i)) and i.name, 'dladdr failed'
print(Path(i.name.decode()).resolve(strict=True))
PY
)"
check_hash 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a "$SQLITE_LIB"
check_hash 4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592 "$STATIC/sha512-x64sse4.o"
check_hash 62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3 "$STATIC/crc32c64.o"
check_hash 195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5 "$STATIC/libdeflatepas.a"
if [[ "${1:-}" == --preflight-only ]]; then
  echo '===== C4-01B LOCAL DEPENDENCY PREFLIGHT PASS ====='
  exit 0
fi
(( $# == 0 )) || stop 'Usage: runner [--preflight-only]'
if pgrep -x ppcx64 >/dev/null || pgrep -x lazbuild >/dev/null; then stop 'Active compiler detected'; fi
W="$(mktemp -d "$WTROOT/restmemory-c4-01b-XXXXXXXX")"
{
  date -Is; hostname; uname -a; lscpu; uptime
  printf 'C3=%s\nC4=%s\nLABS=%s\nworktrees=%s\n' "$C3" "$C4" "$LABS" "$W"
  sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB" "$STATIC/"{sha512-x64sse4.o,crc32c64.o,libdeflatepas.a} "$RUN/runner.sh"
} > "$RUN/provenance.log"
echo '===== ISOLATED SOURCE CHECKOUTS ====='
git clone --bare --single-branch --branch research/restmemory-c4 https://github.com/slapshot/mORMot2.git "$W/framework.git"
git clone --bare --single-branch --branch feature/lab-restmemory-c4 https://github.com/slapshot/mormot2-labs.git "$W/labs.git"
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C4^")" == "$C3" ]]
[[ "$(git --git-dir="$W/framework.git" diff --name-only "$C3" "$C4")" == "$UNIT" ]]
git --git-dir="$W/framework.git" -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol diff --check "$C3" "$C4"
for variant in c3 c4; do
  if [[ "$variant" == c3 ]]; then sha="$C3"; else sha="$C4"; fi
  git --git-dir="$W/framework.git" worktree add --detach "$W/$variant" "$sha"
  git --git-dir="$W/labs.git" worktree add --detach "$W/labs-$variant" "$LABS"
  [[ "$(git -C "$W/$variant" rev-parse HEAD)" == "$sha" ]]
  [[ "$(git -C "$W/labs-$variant" rev-parse HEAD)" == "$LABS" ]]
  mkdir -p "$W/$variant/static/x86_64-linux"
  for obj in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
    install -m 0644 "$STATIC/$obj" "$W/$variant/static/x86_64-linux/$obj"
    cmp "$STATIC/$obj" "$W/$variant/static/x86_64-linux/$obj"
  done
  git -C "$W/$variant" diff --exit-code HEAD
  git -C "$W/labs-$variant" diff --exit-code HEAD
  sha256sum "$W/$variant/$UNIT" >> "$RUN/provenance.log"
done
check_hash c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e "$W/c3/$UNIT"
[[ "$(git hash-object --no-filters "$W/c4/$UNIT")" == 81fad3608b057f47b2415cb866b0e97faabfad0e ]]
# Static dependency hashes match the recovered C3-R1 runner.
printf 'variant\tprofile\tprobe\tassertions\tfailed\texit\theap\tverdict\n' > "$RUN/results.tsv"
BAD=0
run_probe() {
  local variant="$1" profile="$2" probe="$3" n="$4" bin="$5"
  local d="$RUN/$variant/$profile/$probe" rc=0 heap=NA verdict=FAIL observed=-1 failed=-1
  local -a args=() summaries=()
  mkdir -p "$d"; [[ "$probe" == ordinary ]] || args=("$probe")
  (cd "$d"; HEAPTRC="log=$d/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
  mapfile -t summaries < <(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)
  if [[ ${#summaries[@]} == 1 && "${summaries[0]}" =~ assertions=([0-9]+)\ failed=([0-9]+) ]]; then observed="${BASH_REMATCH[1]}"; failed="${BASH_REMATCH[2]}"; fi
  if [[ "$profile" == debug ]]; then
    heap=FAIL
    if [[ -f "$d/heaptrc.log" ]] && grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then heap=PASS; fi
  fi
  if [[ "$rc" == 0 && ${#summaries[@]} == 1 && "${summaries[0]}" == "NATIVE_RESULT assertions=$n failed=0 cases_failed=0" && "$heap" != FAIL ]] && grep -Fq 'All tests passed successfully.' "$d/test.log" && grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"; then verdict=PASS; else BAD=1; tail -n 35 "$d/test.log"; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$profile" "$probe" "$observed" "$failed" "$rc" "$heap" "$verdict" >> "$RUN/results.tsv"
  echo "$variant / $profile / $probe: $verdict ($observed/$n)"
}
for variant in c3 c4; do
  if [[ "$variant" == c3 ]]; then sha="$C3"; else sha="$C4"; fi
  export MORMOT_DIR="$W/$variant" LAB_MORMOT_SHA="$sha"
  for profile in debug benchmark; do
    export LAB_BUILD_PROFILE="$profile"
    d="$RUN/$variant/$profile"; mkdir -p "$d/compiler-cwd"
    echo "===== BUILD $variant $profile ====="
    (cd "$d/compiler-cwd"; bash "$W/labs-$variant/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1 || { tail -n 80 "$d/build.log"; stop "Build $variant $profile"; }
    if [[ "$profile" == debug ]]; then bin="$W/labs-$variant/build/labs/$LAB/$LAB"; else bin="$W/labs-$variant/build/benchmarks/$LAB/$LAB"; fi
    sha256sum "$bin" > "$d/binary.sha256"
    while read -r probe n; do run_probe "$variant" "$profile" "$probe" "$n" "$bin"; done <<'PROBES'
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
cat "$RUN/results.tsv"
(( BAD == 0 )) || stop 'Native regression mismatch'
python3 -I - "$RUN/results.tsv" <<'PYCODE'
import csv, sys
with open(sys.argv[1]) as f: rows = list(csv.DictReader(f, delimiter='\t'))
assert len(rows) == 52
for v in ('c3','c4'):
    for p in ('debug','benchmark'):
        group = [r for r in rows if r['variant']==v and r['profile']==p]
        assert len(group)==13 and len({r['probe'] for r in group})==13
        assert sum(int(r['assertions']) for r in group)==427
        assert all(r['verdict']=='PASS' and r['failed']=='0' and r['exit']=='0' for r in group)
        assert all(r['heap']=='PASS' for r in group) if p=='debug' else all(r['heap']=='NA' for r in group)
print('NATIVE_GATE PASS: 1708/1708 assertions; 52 executions; 26 debug HeapTrc reports')
PYCODE
for variant in c3 c4; do
  for profile in debug benchmark; do sha256sum -c "$RUN/$variant/$profile/binary.sha256"; done
  git -C "$W/$variant" diff --exit-code HEAD
  git -C "$W/labs-$variant" diff --exit-code HEAD
done
echo '===== C4-01B NATIVE COMPARISON COMPLETE ====='
echo 'Review lifecycle results and remaining qualification before C4-02.'
