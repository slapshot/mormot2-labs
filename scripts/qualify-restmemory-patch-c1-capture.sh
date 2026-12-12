#!/usr/bin/env bash
# R7C: capture failure on exact qualified C1, with earlier controls.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE=37b28c0a2f88a062ae572f0d40a5e4ce1740cf91
PATCH=09a975734603a54ec7379bd2933c5eb38db562f0
LABS_REV="$(git -C "$ROOT" rev-parse HEAD)"
LAB=53e-restmemory-tracking
EXPECTED_SQLITE='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
SQLITE_SHA=99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
blue '===== RESTMEMORY-01G-R7C PREFLIGHT ====='
[[ $# == 1 ]] || die "Usage: $0 /path/to/completed/restmemory-c1-worktree-directory"
W="$(realpath -e "$1")" || die 'R7A worktree directory not found'
A="$W/mormot2-ab"
B="$W/mormot2-abc1"
[[ "$(git -C "$A" rev-parse HEAD)" == "$BASE" ]] || die 'AB revision mismatch'
[[ "$(git -C "$B" rev-parse HEAD^)" == "$BASE" ]] || die 'C1 parent mismatch'
for entry in "$B|$PATCH"; do
  dir="${entry%|*}"; expected="${entry##*|}"
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || die "Revision mismatch: $dir"
  git -C "$dir" diff --quiet HEAD -- || die "Modified tracked files: $dir"
  printf '%s: %s\n' "$dir" "$expected"
done
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || die 'FPC version mismatch'
export LAB_SQLITE_MODE=dynamic LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
JOBS=1
git -C "$ROOT" diff --quiet HEAD -- || die 'Labs tracked files differ from HEAD'
command -v flock >/dev/null || die 'flock is required'
exec 9>"$W/restmemory-r7c.lock"
flock -n 9 || die 'Another R7C gate is using these worktrees'
blue "One independent build; runtime tests: sequential"
if [[ -n "${RESTMEMORY_SQLITE_LIB_DIR:-}" ]]; then
  export LD_LIBRARY_PATH="$RESTMEMORY_SQLITE_LIB_DIR"
fi
SQLITE_LIB="$(python3 - <<'PY'
import ctypes as C
from pathlib import Path
class Info(C.Structure):
    _fields_ = [('name', C.c_char_p), ('base', C.c_void_p),
                ('symbol', C.c_char_p), ('address', C.c_void_p)]
lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_sourceid.restype = C.c_char_p
expected = b'2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
if lib.sqlite3_sourceid() != expected:
    raise SystemExit('SQLite source ID differs from R5')
fn = C.CDLL(None).dladdr
fn.argtypes = [C.c_void_p, C.POINTER(Info)]
fn.restype = C.c_int
i = Info()
if not fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(i)) or not i.name:
    raise SystemExit('dladdr failed')
print(Path(i.name.decode()).resolve(strict=True))
PY
)" || die 'SQLite loader preflight failed'
[[ "$(sha256sum "$SQLITE_LIB" | cut -d' ' -f1)" == "$SQLITE_SHA" ]] || die 'SQLite binary hash differs from R5'
mkdir -p "$ROOT/build/evidence"
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R7C-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
finish() {
  local rc=$?
  trap - EXIT
  set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
    sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256" || rc=1
  blue "EVIDENCE: $RUN.tar.xz"
  exit "$rc"
}
trap finish EXIT
LAB_W="$(mktemp -d "$W/concurrent-labs-XXXXXXXX")"
L="$LAB_W/abc1"
git -C "$ROOT" worktree add --detach "$L" "$LABS_REV"
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\ncandidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  sha256sum "$SQLITE_LIB"
  printf 'build_jobs=%s\nruntime_jobs=1\n' "$JOBS"
} > "$RUN/provenance.log"
printf 'variant\tprobe\texit\tassertions\tfailed\texpected_failed\theap\tverdict\n' > "$RUN/results.tsv"
MISMATCH=0
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
run_probe() {
  local variant="$1" probe="$2" total="$3" expected="$4"
  local d="$RUN/$variant/$probe" rc=0 assertions=-1 failed=-1 cases=-1
  local heap=FAIL verdict=UNEXPECTED result expected_rc=0
  local -a args=()
  [[ "$probe" == ordinary ]] || args=("$probe")
  mkdir -p "$d"
  (
    cd "$d"
    HEAPTRC="log=$d/heaptrc.log" timeout 180 "$L/build/labs/$LAB/$LAB" "${args[@]}"
  ) > "$d/test.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$d/exit-status.txt"
  result="$(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)"
  if [[ "$result" =~ ^NATIVE_RESULT\ assertions=([0-9]+)\ failed=([0-9]+)\ cases_failed=([0-9]+)$ ]]; then
    assertions="${BASH_REMATCH[1]}"
    failed="${BASH_REMATCH[2]}"
    cases="${BASH_REMATCH[3]}"
  fi
  if [[ -f "$d/heaptrc.log" ]] &&
     grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then
    heap=PASS
  fi
  (( expected == 0 )) || expected_rc=1
  if [[ "$rc" == "$expected_rc" && "$assertions" == "$total" &&
        "$failed" == "$expected" && "$heap" == PASS ]] &&
     { { (( expected == 0 && cases == 0 )) && grep -Fq 'All tests passed successfully.' "$d/test.log"; } ||
       { (( expected > 0 && cases > 0 )) && grep -Fq 'Some tests FAILED' "$d/test.log"; }; }; then
    if [[ "$(grep -oE 'SQLITE_SOURCE_ID [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} [[:alnum:]]+' "$d/test.log" | sort -u)" == "SQLITE_SOURCE_ID $EXPECTED_SQLITE" ]]; then
      if (( expected == 0 )); then verdict=PASS; else verdict=EXPECTED_REPRODUCTION; fi
    fi
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$probe" "$rc" "$assertions" \
    "$failed" "$expected" "$heap" "$verdict" >> "$RUN/results.tsv"
  if [[ "$verdict" == UNEXPECTED ]]; then
    MISMATCH=1
    red "$variant / $probe: UNEXPECTED (exit=$rc, failed=$failed/$assertions, heap=$heap)"
    tail -n 25 "$d/test.log"
  elif [[ "$verdict" == PASS ]]; then
    green "$variant / $probe: PASS ($assertions assertions)"
  else
    blue "$variant / $probe: expected defect reproduced ($failed/$assertions failed)"
  fi
}
build_variant() {
  local variant="$1" dir="$2" revision="$3" labs="$4" d="$RUN/$1"
  mkdir -p "$d/compiler-cwd"
  blue "===== BUILD $variant: $revision ====="
  if ! (cd "$d/compiler-cwd"; MORMOT_DIR="$dir" LAB_MORMOT_SHA="$revision" LAB_RESTMEMORY_C1=1 \
       bash "$labs/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1; then
    tail -n 60 "$d/build.log"
    red "Build failed: $variant"
    return 1
  fi
  sha256sum "$labs/build/labs/$LAB/$LAB" > "$d/binary.sha256"
  green "BUILD PASS: $variant"
}
SECONDS=0
build_variant abc1 "$B" "$PATCH" "$L"
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
sha256sum --check --status "$RUN/abc1/binary.sha256"
SECONDS=0
run_probe abc1 ordinary 11 0
run_probe abc1 c1-blocked 21 0
run_probe abc1 c1-resolve 33 0
run_probe abc1 c1-concurrent 58 0
run_probe abc1 c1-capture 34 0
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
cat "$RUN/results.tsv"
(( MISMATCH == 0 )) || die 'R7C UNEXPECTED: inspect evidence'
green 'R7C PASS: capture failure and prior controls; no new framework patch'
