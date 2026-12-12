#!/usr/bin/env bash
# Extended regression of the exact R5 A/B pair. Reuse existing worktrees.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE=d3eb95d0cfcc80f25f6093781800564858f46117
PATCH=e69013e03f20ef53db15f508befbf07a8710b33e
LABS_REV=1acaea0483796c02e3ad4733b9ac56346cd63c1a
SQLITE_SHA=99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
blue '===== RESTMEMORY-01G-R5B PREFLIGHT ====='
[[ $# == 1 ]] || die "Usage: $0 /path/to/completed/restmemory-r5-worktree-directory"
W="$(realpath -e "$1")" || die 'R5 worktree directory not found'
A="$W/mormot2-original"
B="$W/mormot2-patch-b"
LA="$W/labs-original"
LB="$W/labs-patch-b"
for entry in "$A|$BASE" "$B|$PATCH" "$LA|$LABS_REV" "$LB|$LABS_REV"; do
  dir="${entry%|*}"; expected="${entry##*|}"
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || die "Revision mismatch: $dir"
  git -C "$dir" diff --quiet HEAD -- || die "Modified tracked files: $dir"
  printf '%s: %s\n' "$dir" "$expected"
done
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || die 'FPC version mismatch'
export LAB_SQLITE_MODE=dynamic LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
JOBS="${RESTMEMORY_BUILD_JOBS:-8}"
[[ "$JOBS" =~ ^([1-9]|1[0-6])$ ]] || die 'RESTMEMORY_BUILD_JOBS must be between 1 and 16'
command -v flock >/dev/null || die 'flock is required'
command -v xargs >/dev/null || die 'xargs is required'
exec 9>"$W/restmemory-r5b.lock"
flock -n 9 || die 'Another R5B gate is using these worktrees'
blue "Parallel compile workers: $JOBS; runtime tests: sequential"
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
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R5B-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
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
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\ncandidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  sha256sum "$SQLITE_LIB"
  printf 'build_jobs=%s\nruntime_jobs=1\n' "$JOBS"
} > "$RUN/provenance.log"
LABS=(03-orm-sqlite 05-transactions 12-sqlite-persistence 23-sqlite-orm
      23b2-cache-consistency 23c-single-writer 23c2-timed-batch
      23d-populated-db 23e-relational-queries 23f-backup-recovery
      53a-restmemory-crud 53b-restmemory-storage 53c-restmemory-benchmark
      53d-restmemory-snapshot 53e-restmemory-tracking)
printf 'variant\tlab\texit\tassertions\tfailed\tverdict\n' > "$RUN/results.tsv"
BAD=0
printf 'variant\tphase\twall_seconds\n' > "$RUN/timing.tsv"
build_one() {
  set -Eeuo pipefail
  local lab="$1" d="$RUN/$variant/$1" rc=0
  mkdir -p "$d" "$d/compiler-cwd"
  # Each lab has a distinct -FU/-FE path. Separate cwd also isolates linker temporaries.
  (
    cd "$d/compiler-cwd"
    MORMOT_DIR="$dir" LAB_MORMOT_SHA="$rev" bash "$L/scripts/build-labs.sh" "$lab"
  ) > "$d/build.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$d/build-exit.txt"
  if [[ "$rc" == 0 && -x "$L/build/labs/$lab/$lab" ]]; then
    sha256sum "$L/build/labs/$lab/$lab" > "$d/binary.sha256"
    printf '\033[1;32mBUILD PASS: %s / %s\033[0m\n' "$variant" "$lab"
  else
    printf '\033[1;31mBUILD FAIL: %s / %s (exit=%s)\033[0m\n' "$variant" "$lab" "$rc"
    return 1
  fi
}
export -f build_one
export RUN
for variant in original patch-b; do
  if [[ "$variant" == original ]]; then dir="$A"; rev="$BASE"; L="$LA"; else dir="$B"; rev="$PATCH"; L="$LB"; fi
  export variant dir rev L
  blue "===== $variant / parallel build ($JOBS workers) ====="
  start_seconds=$SECONDS
  if ! printf '%s\0' "${LABS[@]}" | xargs -0 -r -n1 -P "$JOBS" bash -c 'build_one "$1"' _; then
    BAD=1
  fi
  printf '%s\tbuild\t%s\n' "$variant" "$((SECONDS-start_seconds))" >> "$RUN/timing.tsv"
  blue "===== $variant / sequential native tests ====="
  start_seconds=$SECONDS
  for lab in "${LABS[@]}"; do
    out="$L/build/labs/$lab/runs"
    d="$RUN/$variant/$lab"
    mkdir -p "$d" "$out"
    blue "===== $variant / $lab ====="
    find "$out" -mindepth 1 -maxdepth 1 -type d -name 'run-*' -printf '%f\n' | sort > "$d/before.txt"
    if [[ ! -f "$d/build-exit.txt" || "$(cat "$d/build-exit.txt")" != 0 ||
          ! -s "$d/binary.sha256" ]] || ! sha256sum --check --status "$d/binary.sha256"; then
      BAD=1
      printf '%s\t%s\t%s\t-1\t-1\tBUILD_FAIL\n' "$variant" "$lab" "$(cat "$d/build-exit.txt" 2>/dev/null || echo 1)" >> "$RUN/results.tsv"
      printf '\033[1;31mSKIP TEST: %s / %s (build not verified)\033[0m\n' "$variant" "$lab"
      continue
    fi
    rc=0
    MORMOT_DIR="$dir" LAB_MORMOT_SHA="$rev" LAB_SKIP_BUILD=1 \
      bash "$L/scripts/test-native.sh" "$lab" > "$d/native.log" 2>&1 || rc=$?
    find "$out" -mindepth 1 -maxdepth 1 -type d -name 'run-*' -printf '%f\n' | sort > "$d/after.txt"
    mapfile -t fresh < <(comm -13 "$d/before.txt" "$d/after.txt")
    assertions=-1; failed=-1; verdict=FAIL
    if (( ${#fresh[@]} == 1 )); then
      src="$out/${fresh[0]}"
      for file in test.log heaptrc.log; do
        if [[ -f "$src/$file" ]]; then cp -- "$src/$file" "$d/$file"; fi
      done
      if [[ -f "$d/test.log" ]]; then
        result="$(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)"
        if [[ "$result" =~ ^NATIVE_RESULT\ assertions=([0-9]+)\ failed=([0-9]+)\ cases_failed=([0-9]+)$ ]]; then
          assertions="${BASH_REMATCH[1]}"; failed="${BASH_REMATCH[2]}"
        else
          # Historical suites may print only the TSynTests summary.
          summary="$(grep -E 'Total assertions failed for all test suits:' "$d/test.log" | tail -n 1 | tr -d ',.' || true)"
          if [[ "$summary" =~ :[[:space:]]*([0-9]+)[[:space:]]*/[[:space:]]*([0-9]+) ]]; then
            failed="${BASH_REMATCH[1]}"; assertions="${BASH_REMATCH[2]}"
          fi
        fi
      fi
      if [[ "$rc" == 0 && "$failed" == 0 && "$assertions" -gt 0 &&
            -f "$d/heaptrc.log" ]] &&
         grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log" &&
         grep -Fq "PASS: $lab (native suite + HeapTrc)" "$d/native.log"; then
        verdict=PASS
      fi
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$lab" "$rc" "$assertions" "$failed" "$verdict" >> "$RUN/results.tsv"
    if [[ "$verdict" == PASS ]]; then printf '\033[1;32mPASS: %s (%s assertions)\033[0m\n' "$lab" "$assertions"
    else BAD=1; printf '\033[1;31mFAIL: %s (exit=%s)\033[0m\n' "$lab" "$rc"; tail -n 25 "$d/native.log"; fi
  done
  printf '%s\truntime\t%s\n' "$variant" "$((SECONDS-start_seconds))" >> "$RUN/timing.tsv"
done
cat "$RUN/timing.tsv"
# Same source and tests: different assertion totals require explanation.
if ! awk -F '\t' 'NR==1{next} $1=="original"{n[$2]=$4;next} $1=="patch-b" && n[$2]!=$4{print "Assertion-count mismatch: "$2;bad=1} END{exit bad}' "$RUN/results.tsv"; then BAD=1; fi
cat "$RUN/results.tsv"
(( BAD == 0 )) || die 'R5B regression mismatch; inspect evidence'
printf '\033[1;32mR5B PASS: 30 targeted native suite executions\033[0m\n'
