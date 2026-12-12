#!/usr/bin/env bash
# R7D4: EngineUpdate mask fix on AB and ABC1, O1/O2.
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
blue '===== RESTMEMORY-01G-R7D4 PREFLIGHT ====='
[[ $# == 1 ]] || die "Usage: $0 /path/to/completed/restmemory-c1-worktree-directory"
W="$(realpath -e "$1")" || die 'R7A worktree directory not found'
A="$W/mormot2-ab"
B="$W/mormot2-abc1"
[[ "$(git -C "$A" rev-parse HEAD)" == "$BASE" ]] || die 'AB revision mismatch'
[[ "$(git -C "$B" rev-parse HEAD^)" == "$BASE" ]] || die 'C1 parent mismatch'
for entry in "$A|$BASE" "$B|$PATCH"; do
  dir="${entry%|*}"; expected="${entry##*|}"
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || die "Revision mismatch: $dir"
  git -C "$dir" diff --quiet HEAD -- || die "Modified tracked files: $dir"
  printf '%s: %s\n' "$dir" "$expected"
done
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || die 'FPC version mismatch'
export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl
JOBS=6
git -C "$ROOT" diff --quiet HEAD -- || die 'Labs tracked files differ from HEAD'
command -v flock >/dev/null || die 'flock is required'
exec 9>"$W/restmemory-r7d4.lock"
flock -n 9 || die 'Another R7D4 gate is using these worktrees'
blue "Six independent builds: AB / ABD / ABC1D, O1/O2, no HeapTrc"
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
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R7D4-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
finish() {
  local rc=$?
  trap - EXIT
  set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  tar --exclude="*/units" --exclude="*/compiler-cwd" --exclude="*/$LAB" -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
    sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256" || rc=1
  blue "EVIDENCE: $RUN.tar.xz"
  exit "$rc"
}
trap finish EXIT
LAB_W="$(mktemp -d "$W/engine-mask-candidates-XXXXXXXX")"
L="$LAB_W/labs"
git -C "$ROOT" worktree add --detach "$L" "$LABS_REV"
SOURCE=src/orm/mormot.orm.storage.pas
declare -A dirs revs
dirs[ab]="$A"
revs[ab]="$BASE"
for variant in abd abc1d; do
  dir="$LAB_W/mormot2-$variant"
  parent="$BASE"
  source_dir="$A"
  if [[ "$variant" == abc1d ]]; then parent="$PATCH"; source_dir="$B"; fi
  git -C "$A" worktree add --detach "$dir" "$parent"
  if [[ -d "$source_dir/static/x86_64-linux" && ! -e "$dir/static/x86_64-linux" ]]; then
    mkdir -p "$dir/static"
    cp -aL -- "$source_dir/static/x86_64-linux" "$dir/static/x86_64-linux"
  fi
  python3 "$L/scripts/patches/restmemory-engine-mask.py" "$dir/$SOURCE"
  git -C "$dir" -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol diff --check
  [[ "$(git -C "$dir" diff --name-only)" == "$SOURCE" ]] || die 'Unexpected patch scope'
  git -C "$dir" diff -- "$SOURCE" > "$RUN/$variant.diff"
  git -C "$dir" add -- "$SOURCE"
  git -C "$dir" -c commit.gpgsign=false commit -m "fix(orm): collect modified fields in non-unique EngineUpdate"
  dirs[$variant]="$dir"
  revs[$variant]="$(git -C "$dir" rev-parse HEAD)"
  git -C "$dir" format-patch -1 --stdout HEAD > "$RUN/$variant.patch"
done
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\nreference_candidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  for variant in ab abd abc1d; do
    printf '%s_revision=%s\n%s_directory=%s\n' "$variant" "${revs[$variant]}" "$variant" "${dirs[$variant]}"
  done
  sha256sum "$SQLITE_LIB" "$FPC_BIN"
  uname -srmo
  lscpu
  printf 'build_jobs=6\nruntime_jobs=1\nprofiles=O1/O2 no gh/g/gl\n'
} > "$RUN/provenance.log"
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
build_profile() {
  local variant="$1" opt="$2" profile="$1-o$2" dir="${dirs[$1]}" d="$RUN/$1-o$2"
  local -a cmd=("$FPC_BIN" -B -MDelphi "-O$opt" -Tlinux -Px86_64 -Se10 -dNOSQLITE3STATIC)
  [[ "$(git -C "$dir" rev-parse HEAD)" == "${revs[$variant]}" ]] || return 1
  git -C "$dir" diff --quiet HEAD -- src || return 1
  [[ "$variant" != abc1d ]] || cmd+=(-dLAB_RESTMEMORY_C1)
  mkdir -p "$d/units" "$d/compiler-cwd"
  for sub in "" /core /net; do cmd+=("-Fi$dir/src$sub"); done
  for sub in app core crypt db lib net orm rest soa script misc; do cmd+=("-Fu$dir/src/$sub"); done
  cmd+=("-Fu$L/labs/$LAB" "-Fu$L/labs/support" "-Fl$dir/static/x86_64-linux"
    "-FU$d/units" "-FE$d" "-o$d/$LAB" "$L/labs/$LAB/main.pas")
  printf '%q ' "${cmd[@]}" > "$d/command.txt"
  printf '\n' >> "$d/command.txt"
  blue "===== BUILD $profile ====="
  if ! (cd "$d/compiler-cwd"; "${cmd[@]}") > "$d/build.log" 2>&1; then
    tail -n 40 "$d/build.log"; return 1
  fi
  sha256sum "$d/$LAB" > "$d/binary.sha256"
  green "BUILD PASS: $profile"
}
SECONDS=0
pids=()
for variant in ab abd abc1d; do
  for opt in 1 2; do
    (trap - EXIT; build_profile "$variant" "$opt") &
    pids+=("$!")
  done
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
(( failed == 0 )) || die 'Diagnostic build failed'
printf 'variant\tprofile\tmode\texit\tassertions\tfailed\tsource_id\tverdict\n' > "$RUN/results.tsv"
INFRA=0
BASE_FAIL=0
CANDIDATE_FAIL=0
run_sample() {
  local variant="$1" opt="$2" mode="$3" profile="$1-o$2" d="$RUN/$1-o$2/$3"
  local rc=0 sid=FAIL verdict=FAIL assertions=NA fails=NA result expected
  local -a args=("$mode")
  [[ "$mode" != flush-observe ]] || args+=(1000)
  mkdir -p "$d"
  sha256sum --check --status "$RUN/$profile/binary.sha256"
  (cd "$d"; timeout 180 "$RUN/$profile/$LAB" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$d/exit-status.txt"
  if [[ "$(grep '^SQLITE_SOURCE_ID ' "$d/test.log" | sort -u)" == "SQLITE_SOURCE_ID $EXPECTED_SQLITE" ]]; then sid=PASS; fi
  if [[ "$mode" == flush-observe ]]; then
    if [[ "$rc" == 0 ]] && grep -q '^FLUSH_BENCH rows=1000 ' "$d/test.log"; then verdict=PASS
    elif [[ "$rc" != 1 ]] || ! grep -q '^FAIL ' "$d/test.log"; then verdict=INVALID; fi
  else
    case "$mode" in
      mask-direct) expected=12 ;;
      mask-diagnostic) expected=84 ;;
      engine-mask) expected=17 ;;
      c1-blocked) expected=21 ;;
      c1-resolve) expected=33 ;;
      c1-concurrent) expected=58 ;;
      c1-capture) expected=34 ;;
      *) die "Unknown probe $mode" ;;
    esac
    result="$(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)"
    if [[ "$result" =~ ^NATIVE_RESULT\ assertions=([0-9]+)\ failed=([0-9]+)\ cases_failed=([0-9]+)$ ]]; then
      assertions="${BASH_REMATCH[1]}"; fails="${BASH_REMATCH[2]}"
      if [[ "$assertions" != "$expected" ]]; then verdict=INVALID
      elif [[ "$rc" == 0 && "$fails" == 0 ]]; then verdict=PASS
      elif [[ "$rc" != 1 || "$fails" == 0 ]]; then verdict=INVALID; fi
    else verdict=INVALID; fi
  fi
  [[ "$sid" == PASS ]] || verdict=INVALID
  case "$verdict" in
    INVALID) INFRA=1 ;;
    FAIL)
      if [[ "$variant" == ab ]]; then BASE_FAIL=1; fi
      if [[ "$variant" != ab ]]; then CANDIDATE_FAIL=1; fi ;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$profile" "$mode" "$rc" "$assertions" "$fails" "$sid" "$verdict" >> "$RUN/results.tsv"
  if [[ "$verdict" == PASS ]]; then green "$profile $mode PASS"; else red "$profile $mode $verdict"; tail -n 25 "$d/test.log"; fi
}
SECONDS=0
for variant in ab abd abc1d; do
  for opt in 1 2; do
    for mode in flush-observe mask-diagnostic mask-direct engine-mask; do
      run_sample "$variant" "$opt" "$mode"
    done
    if [[ "$variant" == abc1d ]]; then
      for mode in c1-blocked c1-resolve c1-concurrent c1-capture; do
        run_sample "$variant" "$opt" "$mode"
      done
    fi
  done
done
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
cat "$RUN/results.tsv"
printf 'baseline_failure=%s\ncandidate_failure=%s\ninvalid=%s\n' "$BASE_FAIL" "$CANDIDATE_FAIL" "$INFRA" > "$RUN/diagnostic-outcome.txt"
(( INFRA == 0 )) || die 'R7D4 invalid or incomplete diagnostic'
(( BASE_FAIL == 1 )) || die 'R7D4 inconclusive: no baseline failure reproduced'
(( CANDIDATE_FAIL == 0 )) || die 'R7D4 one or both EngineUpdate candidates failed'
green 'R7D4 PASS: baseline failure reproduced, ABD and ABC1D pass targeted probes'
