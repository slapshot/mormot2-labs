#!/usr/bin/env bash
# R7D6: release benchmark, paired ABD vs ABC1D, sequential execution.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE=276b2de765ceab2963494304eb76318c7d8dd7a0
PATCH=150a8b5d70bb199751e053aa021cc53fc5fb8c2d
FPC_SHA=1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b
LABS_REV="$(git -C "$ROOT" rev-parse HEAD)"
LAB=53e-restmemory-tracking
EXPECTED_SQLITE='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
SQLITE_SHA=99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
die() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }
blue '===== RESTMEMORY-01G-R7D6 PREFLIGHT ====='
[[ $# == 1 ]] || die "Usage: $0 /path/to/completed/engine-mask-candidates-directory"
W="$(realpath -e "$1")" || die 'R7D4 worktree directory not found'
A="$W/mormot2-abd"
B="$W/mormot2-abc1d"
[[ "$(git -C "$A" rev-parse HEAD^)" == 37b28c0a2f88a062ae572f0d40a5e4ce1740cf91 ]] || die 'ABD parent mismatch'
[[ "$(git -C "$B" rev-parse HEAD^)" == 09a975734603a54ec7379bd2933c5eb38db562f0 ]] || die 'ABC1D parent mismatch'
for entry in "$A|$BASE" "$B|$PATCH"; do
  dir="${entry%|*}"; expected="${entry##*|}"
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$expected" ]] || die "Revision mismatch: $dir"
  git -C "$dir" diff --quiet HEAD -- || die "Modified tracked files: $dir"
  printf '%s: %s\n' "$dir" "$expected"
done
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || die 'FPC version mismatch'
[[ "$(sha256sum "$FPC_BIN" | cut -d' ' -f1)" == "$FPC_SHA" ]] || die 'FPC binary differs from R7D4'
export LAB_SQLITE_MODE=dynamic LAB_BUILD_PROFILE=benchmark LAB_MEMORY_MANAGER=rtl
JOBS=2
git -C "$ROOT" diff --quiet HEAD -- || die 'Labs tracked files differ from HEAD'
command -v flock >/dev/null || die 'flock is required'
exec 9>"$W/restmemory-r7d6.lock"
flock -n 9 || die 'Another R7D6 gate is using these worktrees'
blue "Two isolated release builds; benchmark processes: sequential"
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
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R7D6-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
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
LAB_W="$(mktemp -d "$W/bench-labs-XXXXXXXX")"
L="$LAB_W/abd"
LP="$LAB_W/abc1d"
git -C "$ROOT" worktree add --detach "$L" "$LABS_REV"
git -C "$ROOT" worktree add --detach "$LP" "$LABS_REV"
{
  date --iso-8601=seconds
  printf 'labs=%s\nbaseline=%s\ncandidate=%s\nfpc=%s\nsqlite=%s\n' \
    "$LABS_REV" "$BASE" "$PATCH" "$("$FPC_BIN" -iV)" "$SQLITE_LIB"
  sha256sum "$SQLITE_LIB" "$FPC_BIN"
  printf 'build_jobs=%s\nruntime_jobs=1\nprofile=benchmark O2\nrepetitions=5\nwarmups=1\n' "$JOBS"
  uname -srmo
  lscpu
  if [[ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]]; then cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor; fi
} > "$RUN/provenance.log"
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
build_variant() {
  local variant="$1" dir="$2" revision="$3" labs="$4" d="$RUN/$1"
  mkdir -p "$d/compiler-cwd"
  blue "===== BUILD $variant: $revision ====="
  if ! (cd "$d/compiler-cwd"; MORMOT_DIR="$dir" LAB_MORMOT_SHA="$revision" LAB_RESTMEMORY_C1=0 \
       bash "$labs/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1; then
    tail -n 60 "$d/build.log"
    red "Build failed: $variant"
    return 1
  fi
  sha256sum "$labs/build/benchmarks/$LAB/$LAB" > "$d/binary.sha256"
  green "BUILD PASS: $variant"
}
SECONDS=0
(trap - EXIT; build_variant abd "$A" "$BASE" "$L") &
pid_a=$!
(trap - EXIT; build_variant abc1d "$B" "$PATCH" "$LP") &
pid_b=$!
failed=0
wait "$pid_a" || failed=1
wait "$pid_b" || failed=1
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
(( failed == 0 )) || die 'Release build failed'
sha256sum --check --status "$RUN/abd/binary.sha256"
sha256sum --check --status "$RUN/abc1d/binary.sha256"
run_sample() {
  local variant="$1" rows="$2" rep="$3" labs d
  if [[ "$variant" == abd ]]; then labs="$L"; else labs="$LP"; fi
  d="$RUN/$variant/$rows/$rep"
  mkdir -p "$d"
  blue "$variant rows=$rows repetition=$rep (0=warmup)"
  if ! (cd "$d"; timeout 180 "$labs/build/benchmarks/$LAB/$LAB" flush-bench "$rows") > "$d/test.log" 2>&1; then
    tail -n 40 "$d/test.log"
    die 'Native benchmark failed'
  fi
  grep -Fqx "SQLITE_SOURCE_ID $EXPECTED_SQLITE" "$d/test.log" || die 'SQLite source ID mismatch'
  grep '^FLUSH_BENCH ' "$d/test.log" || die 'Missing benchmark result'
}
SECONDS=0
for rows in 1000 10000 100000; do
  for rep in 0 1 2 3 4 5; do
    if (( rep % 2 == 0 )); then order=(abd abc1d); else order=(abc1d abd); fi
    for variant in "${order[@]}"; do run_sample "$variant" "$rows" "$rep"; done
  done
done
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
python3 "$ROOT/scripts/summarize-restmemory-c1-bench.py" "$RUN" abd abc1d
green 'R7D6 PASS: native SQL oracles and complete paired measurements; no performance threshold'
