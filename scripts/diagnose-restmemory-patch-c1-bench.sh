#!/usr/bin/env bash
# R7D1: diagnostic matrix, same workload, plain and observed targets.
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
blue '===== RESTMEMORY-01G-R7D1 PREFLIGHT ====='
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
JOBS=4
git -C "$ROOT" diff --quiet HEAD -- || die 'Labs tracked files differ from HEAD'
command -v flock >/dev/null || die 'flock is required'
exec 9>"$W/restmemory-r7d1.lock"
flock -n 9 || die 'Another R7D1 gate is using these worktrees'
blue "Four isolated profile builds; diagnostic processes: sequential"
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
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R7D1-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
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
LAB_W="$(mktemp -d "$W/bench-diagnostic-labs-XXXXXXXX")"
L="$LAB_W/ab"
LP="$LAB_W/abc1"
git -C "$ROOT" worktree add --detach "$L" "$LABS_REV"
git -C "$ROOT" worktree add --detach "$LP" "$LABS_REV"
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\ncandidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  sha256sum "$SQLITE_LIB"
  printf 'build_jobs=%s\nruntime_jobs=1\nprofiles=debug O1 and benchmark O2\nrows=1000\n' "$JOBS"
  uname -srmo
  lscpu
  if [[ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]]; then cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor; fi
} > "$RUN/provenance.log"
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
build_variant() {
  local variant="$1" dir="$2" revision="$3" labs="$4" profile="$5" out d
  d="$RUN/$variant/$profile"
  if [[ "$profile" == debug ]]; then out=labs; else out=benchmarks; fi
  mkdir -p "$d/compiler-cwd"
  blue "===== BUILD $variant $profile ====="
  if ! (cd "$d/compiler-cwd"; MORMOT_DIR="$dir" LAB_MORMOT_SHA="$revision" \
      LAB_BUILD_PROFILE="$profile" LAB_RESTMEMORY_C1=0 \
      bash "$labs/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1; then
    tail -n 40 "$d/build.log"
    return 1
  fi
  sha256sum "$labs/build/$out/$LAB/$LAB" > "$d/binary.sha256"
  green "BUILD PASS: $variant $profile"
}
SECONDS=0
pids=()
for profile in debug benchmark; do
  (trap - EXIT; build_variant ab "$A" "$BASE" "$L" "$profile") &
  pids+=("$!")
  (trap - EXIT; build_variant abc1 "$B" "$PATCH" "$LP" "$profile") &
  pids+=("$!")
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
(( failed == 0 )) || die 'Diagnostic build failed'
printf 'variant\tprofile\tmode\texit\tsource_id\theap\tresult\n' > "$RUN/results.tsv"
MISMATCH=0
run_sample() {
  local variant="$1" profile="$2" mode="$3" labs out d rc=0 sid=FAIL heap=NA verdict=FAIL
  if [[ "$variant" == ab ]]; then labs="$L"; else labs="$LP"; fi
  if [[ "$profile" == debug ]]; then out=labs; heap=FAIL; else out=benchmarks; fi
  d="$RUN/$variant/$profile/$mode"
  mkdir -p "$d"
  sha256sum --check --status "$RUN/$variant/$profile/binary.sha256"
  blue "$variant $profile $mode"
  (cd "$d"; HEAPTRC="log=$d/heaptrc.log" timeout 180 "$labs/build/$out/$LAB/$LAB" "$mode" 1000) > "$d/test.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$d/exit-status.txt"
  if grep -Fqx "SQLITE_SOURCE_ID $EXPECTED_SQLITE" "$d/test.log"; then sid=PASS; fi
  if [[ "$profile" == debug ]] && [[ -f "$d/heaptrc.log" ]] &&
     grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then heap=PASS; fi
  if [[ "$rc" == 0 && "$sid" == PASS && "$heap" != FAIL ]] &&
     grep -q '^FLUSH_BENCH rows=1000 ' "$d/test.log"; then
    verdict=PASS
  else
    MISMATCH=1
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$variant" "$profile" "$mode" "$rc" "$sid" "$heap" "$verdict" >> "$RUN/results.tsv"
  if [[ "$verdict" == FAIL ]]; then red "$variant $profile $mode failed"; tail -n 25 "$d/test.log"; fi
}
SECONDS=0
for profile in debug benchmark; do
  for variant in ab abc1; do
    for mode in flush-bench flush-diagnose flush-observe; do
      run_sample "$variant" "$profile" "$mode"
    done
  done
done
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
cat "$RUN/results.tsv"
(( MISMATCH == 0 )) || die 'R7D1 workload failure: all available diagnostic logs retained'
green 'R7D1 PASS: all diagnostic workloads completed; rerun R7D for performance measurements'
