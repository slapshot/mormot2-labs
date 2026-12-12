#!/usr/bin/env bash
# R7D5: independent upstream vs D-only qualification; R1 recognizes two specific observed baseline aborts.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE=d3eb95d0cfcc80f25f6093781800564858f46117
ABD=276b2de765ceab2963494304eb76318c7d8dd7a0
PATCH=150a8b5d70bb199751e053aa021cc53fc5fb8c2d
FPC_SHA=1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b
LABS_REV="$(git -C "$ROOT" rev-parse HEAD)"
LAB=53e-restmemory-tracking
EXPECTED_SQLITE='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
SQLITE_SHA=99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
blue '===== RESTMEMORY-01G-R7D5 PREFLIGHT ====='
[[ $# == 1 ]] || die "Usage: $0 /path/to/completed/engine-mask-candidates-directory"
W="$(realpath -e "$1")" || die 'R7D4 worktree directory not found'
A="$W/mormot2-abd"
B="$W/mormot2-abc1d"
git -C "$A" cat-file -e "$BASE^{commit}" || die 'Original upstream commit unavailable'
for entry in "$A|$ABD" "$B|$PATCH"; do
  dir="${entry%|*}"; expected="${entry##*|}"
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || die "Revision mismatch: $dir"
  git -C "$dir" diff --quiet HEAD -- || die "Modified tracked files: $dir"
  printf '%s: %s\n' "$dir" "$expected"
done
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || die 'FPC version mismatch'
export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl
[[ "$(sha256sum "$FPC_BIN" | cut -d' ' -f1)" == "$FPC_SHA" ]] || die 'FPC binary differs from R7D4'
JOBS=5
git -C "$ROOT" diff --quiet HEAD -- || die 'Labs tracked files differ from HEAD'
command -v flock >/dev/null || die 'flock is required'
exec 9>"$W/restmemory-r7d5.lock"
flock -n 9 || die 'Another R7D5 gate is using these worktrees'
blue "Five independent builds: upstream/D-only debug and O2, ABC1D debug"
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
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R7D5-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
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
LAB_W="$(mktemp -d "$W/engine-mask-isolated-XXXXXXXX")"
L="$LAB_W/labs"
git -C "$ROOT" worktree add --detach "$L" "$LABS_REV"
SOURCE=src/orm/mormot.orm.storage.pas
declare -A dirs revs
for variant in upstream d; do
  dir="$LAB_W/mormot2-$variant"
  git -C "$A" worktree add --detach "$dir" "$BASE"
  if [[ -d "$A/static/x86_64-linux" && ! -e "$dir/static/x86_64-linux" ]]; then
    mkdir -p "$dir/static"
    cp -aL -- "$A/static/x86_64-linux" "$dir/static/x86_64-linux"
  fi
  if [[ "$variant" == d ]]; then
    python3 "$L/scripts/patches/restmemory-engine-mask.py" "$dir/$SOURCE"
    git -C "$dir" -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol diff --check
    [[ "$(git -C "$dir" diff --name-only)" == "$SOURCE" ]] || die 'Unexpected D patch scope'
    git -C "$dir" diff -- "$SOURCE" > "$RUN/d.diff"
    git -C "$dir" add -- "$SOURCE"
    git -C "$dir" -c commit.gpgsign=false commit -m 'fix(orm): collect modified fields in non-unique EngineUpdate'
    git -C "$dir" format-patch -1 --stdout HEAD > "$RUN/d.patch"
  fi
  dirs[$variant]="$dir"
  revs[$variant]="$(git -C "$dir" rev-parse HEAD)"
done
[[ "$(git -C "${dirs[d]}" rev-parse HEAD^)" == "$BASE" ]] || die 'D-only parent mismatch'
dirs[abc1d]="$B"
revs[abc1d]="$PATCH"
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\nreference_candidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  for variant in upstream d abc1d; do
    printf '%s_revision=%s\n%s_directory=%s\n' "$variant" "${revs[$variant]}" "$variant" "${dirs[$variant]}"
  done
  sha256sum "$SQLITE_LIB" "$FPC_BIN"
  uname -srmo
  lscpu
  printf 'build_jobs=5\nruntime_jobs=1\nprofiles=debug O1/g/gl/gh and release O2\n'
} > "$RUN/provenance.log"
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
build_profile() {
  local variant="$1" opt="$2" profile="$1-$2" dir="${dirs[$1]}" d="$RUN/$1-$2"
  local -a cmd=("$FPC_BIN" -B -MDelphi -Tlinux -Px86_64 -Se10 -dNOSQLITE3STATIC)
  if [[ "$opt" == debug ]]; then cmd+=(-O1 -g -gl -gh); else cmd+=(-O2); fi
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
for variant in upstream d abc1d; do
  for opt in debug release; do
    if [[ "$variant" == abc1d && "$opt" == release ]]; then continue; fi
    (trap - EXIT; build_profile "$variant" "$opt") &
    pids+=("$!")
  done
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
(( failed == 0 )) || die 'Diagnostic build failed'
printf 'variant\tprofile\tmode\texit\tassertions\tfailed\tsource_id\theap\tverdict\n' > "$RUN/results.tsv"
INFRA=0
BASE_FAIL=0
CANDIDATE_FAIL=0
run_sample() {
  local variant="$1" opt="$2" mode="$3" profile="$1-$2" d="$RUN/$1-$2/$3"
  local rc=0 sid=FAIL verdict=FAIL assertions=NA fails=NA result expected heap=NA
  local -a args=("$mode")
  if [[ "$mode" == ordinary ]]; then args=(); fi
  [[ "$mode" != flush-observe ]] || args+=(1000)
  mkdir -p "$d"
  sha256sum --check --status "$RUN/$profile/binary.sha256"
  (cd "$d"; HEAPTRC="log=$d/heaptrc.log" timeout 180 "$RUN/$profile/$LAB" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$d/exit-status.txt"
  if [[ "$(grep '^SQLITE_SOURCE_ID ' "$d/test.log" | sort -u)" == "SQLITE_SOURCE_ID $EXPECTED_SQLITE" ]]; then sid=PASS; fi
  if [[ "$mode" == flush-observe ]]; then
    if [[ "$rc" == 0 ]] && grep -q '^FLUSH_BENCH rows=1000 ' "$d/test.log"; then verdict=PASS
    elif [[ "$rc" != 1 ]] || ! grep -q '^FAIL ' "$d/test.log"; then verdict=INVALID; fi
  else
    case "$mode" in
      ordinary) expected=11 ;;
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
      if [[ "$assertions" != "$expected" ]]; then
        verdict=INVALID
        # The original framework may abort the suite after a proven bad dirty
        # mask. Never accept a short run on a corrected candidate.
        if bash "$L/scripts/classify-restmemory-baseline-abort.sh" \
            "$variant" "$mode" "$rc" "$d/test.log"; then
          verdict=BASELINE_ABORT
        fi
      elif [[ "$rc" == 0 && "$fails" == 0 ]]; then verdict=PASS
      elif [[ "$rc" != 1 || "$fails" == 0 ]]; then verdict=INVALID; fi
    else verdict=INVALID; fi
  fi
  if [[ "$opt" == debug ]]; then
    heap=FAIL
    if [[ -f "$d/heaptrc.log" ]] && grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then heap=PASS; fi
  fi
  [[ "$sid" == PASS && "$heap" != FAIL ]] || verdict=INVALID
  case "$verdict" in
    INVALID) INFRA=1 ;;
    BASELINE_ABORT)
      if [[ "$variant" != upstream ]]; then INFRA=1; fi
      if [[ "$variant" == upstream && "$opt" == release && "$mode" == engine-mask ]]; then BASE_FAIL=1; fi ;;
    FAIL)
      if [[ "$variant" == upstream && "$opt" == release && "$mode" == engine-mask ]]; then BASE_FAIL=1; fi
      if [[ "$variant" != upstream ]]; then CANDIDATE_FAIL=1; fi
      if [[ "$variant" == upstream && "$mode" == mask-direct ]]; then INFRA=1; fi ;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$profile" "$mode" "$rc" "$assertions" "$fails" "$sid" "$heap" "$verdict" >> "$RUN/results.tsv"
  if [[ "$verdict" == PASS ]]; then green "$profile $mode PASS"; else red "$profile $mode $verdict"; tail -n 25 "$d/test.log"; fi
}
SECONDS=0
for variant in upstream d abc1d; do
  for opt in debug release; do
    if [[ "$variant" == abc1d && "$opt" == release ]]; then continue; fi
    for mode in flush-observe mask-diagnostic mask-direct engine-mask; do
      run_sample "$variant" "$opt" "$mode"
    done
    if [[ "$variant" == abc1d ]]; then
      for mode in ordinary c1-blocked c1-resolve c1-concurrent c1-capture; do
        run_sample "$variant" "$opt" "$mode"
      done
    fi
  done
done
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
cat "$RUN/results.tsv"
printf 'baseline_failure=%s\ncandidate_failure=%s\ninvalid=%s\n' "$BASE_FAIL" "$CANDIDATE_FAIL" "$INFRA" > "$RUN/diagnostic-outcome.txt"
(( INFRA == 0 )) || die 'R7D5 invalid or incomplete diagnostic'
(( BASE_FAIL == 1 )) || die 'R7D5 inconclusive: no baseline failure reproduced'
(( CANDIDATE_FAIL == 0 )) || die 'R7D5 one or both EngineUpdate candidates failed'
green 'R7D5 PASS: original release EngineUpdate failure reproduced, isolated D and combined debug controls pass'
