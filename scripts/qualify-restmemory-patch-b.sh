#!/usr/bin/env bash
# R5: qualify only the empty-storage deletion correction.
# No push, reset, checkout of the operator's main tree, or product access.
set -Eeuo pipefail
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
die() { red "PREFLIGHT FAIL: $*"; exit 1; }
trap 'rc=$?; red "R5 ERROR: line $LINENO, exit=$rc, command=$BASH_COMMAND"; exit "$rc"' ERR
blue '===== RESTMEMORY-01G-R5 PREFLIGHT ====='
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="$(realpath -e "${MORMOT_DIR:-$HOME/MyProjects/Dev-Projects/pascal/mORMot2-upstream}")" ||
  die 'MORMOT_DIR does not resolve to an existing path'
WORKTREES="${RESTMEMORY_WORKTREES:-$HOME/MyProjects/Dev-Projects/worktrees}"
BASE=d3eb95d0cfcc80f25f6093781800564858f46117
LAB=53e-restmemory-tracking
SOURCE=src/orm/mormot.orm.storage.pas
EXPECTED_SQLITE='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
FPC_BIN="$(command -v "${FPC_BIN:-fpc}")" || die 'FPC executable not found'
export FPC_BIN
# Preserve the operator's loader environment. Explicit override is optional.
if [[ -n "${RESTMEMORY_SQLITE_LIB_DIR:-}" ]]; then
  [[ -d "$RESTMEMORY_SQLITE_LIB_DIR" ]] || die "SQLite override directory not found: $RESTMEMORY_SQLITE_LIB_DIR"
  export LD_LIBRARY_PATH="$RESTMEMORY_SQLITE_LIB_DIR"
fi
export LAB_SQLITE_MODE=dynamic LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
printf 'Labs: %s\nUpstream: %s\nWorktrees: %s\nFPC: %s\nLD_LIBRARY_PATH: %s\n' \
  "$ROOT" "$UPSTREAM" "$WORKTREES" "$FPC_BIN" "${LD_LIBRARY_PATH:-<system loader defaults>}"
[[ -x "$FPC_BIN" ]] || die "FPC is not executable: $FPC_BIN"
VERSION="$("$FPC_BIN" -iV)" || die 'FPC version query failed'
[[ "$VERSION" == 3.2.5 ]] || die "Expected FPC 3.2.5, found $VERSION"
green "FPC $VERSION"
command -v python3 >/dev/null || die 'Missing command: python3'
# Linux mORMot2's SQLITE_LIBRARY_DEFAULT_NAME is libsqlite3.so.0.
# Ask the actual dynamic loader, then query that same loaded library.
SQLITE_INFO="$(python3 - <<'PY'
import ctypes as C
from pathlib import Path
class DlInfo(C.Structure):
    _fields_ = [('dli_fname', C.c_char_p), ('dli_fbase', C.c_void_p),
                ('dli_sname', C.c_char_p), ('dli_saddr', C.c_void_p)]
lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_libversion.restype = C.c_char_p
lib.sqlite3_sourceid.restype = C.c_char_p
dladdr = C.CDLL(None).dladdr
dladdr.argtypes = [C.c_void_p, C.POINTER(DlInfo)]
dladdr.restype = C.c_int
info = DlInfo()
if not dladdr(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(info)) or not info.dli_fname:
    raise SystemExit('dladdr could not locate loaded SQLite library')
path = Path(info.dli_fname.decode()).resolve(strict=True)
print(path, lib.sqlite3_libversion().decode(), lib.sqlite3_sourceid().decode(), sep='\t')
PY
)" || die 'Cannot resolve SQLite through the Linux dynamic loader'
IFS=$'\t' read -r SQLITE_LIB SQLITE_VERSION SQLITE_SOURCE_ID <<< "$SQLITE_INFO"
printf 'SQLite library: %s\nSQLite version: %s\nSQLite source ID: %s\n' \
  "$SQLITE_LIB" "$SQLITE_VERSION" "$SQLITE_SOURCE_ID"
[[ -f "$SQLITE_LIB" ]] || die 'Resolved SQLite library file not found'
[[ "$SQLITE_VERSION" == 3.54.1 && "$SQLITE_SOURCE_ID" == "$EXPECTED_SQLITE" ]] ||
  die 'SQLite does not match R1-R3; choose the correct loader path explicitly, do not change the baseline'
[[ "$(sha256sum "$SQLITE_LIB" | cut -d' ' -f1)" == "99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a" ]] ||
  die 'SQLite binary hash differs from R4'
green 'SQLite version, source ID and library hash match R4'
[[ -f "$UPSTREAM/$SOURCE" ]] || die "Missing upstream source: $UPSTREAM/$SOURCE"
TOP="$(git -C "$UPSTREAM" rev-parse --show-toplevel)" || die 'MORMOT_DIR is not a Git checkout'
[[ "$(realpath -e "$TOP")" == "$UPSTREAM" ]] || die 'MORMOT_DIR must be the checkout root'
if ! git -C "$UPSTREAM" diff --quiet HEAD -- src; then
  git -C "$UPSTREAM" status --short -- src
  die 'Upstream tracked sources differ from HEAD; not modifying them'
fi
if ! git -C "$ROOT" diff --quiet HEAD --; then
  git -C "$ROOT" status --short
  die 'Labs tracked files differ from HEAD; not modifying them'
fi
green 'Tracked source checks passed'
git -C "$UPSTREAM" var GIT_AUTHOR_IDENT >/dev/null || die 'Git author identity is missing'
git -C "$UPSTREAM" var GIT_COMMITTER_IDENT >/dev/null || die 'Git committer identity is missing'
for cmd in python3 timeout tar xz sha256sum; do
  command -v "$cmd" >/dev/null || die "Missing command: $cmd"
done
mkdir -p "$WORKTREES" "$ROOT/build/evidence"
green 'Preflight PASS'
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R5-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
W="$(mktemp -d "$WORKTREES/restmemory-r5-XXXXXXXX")"
CANDIDATE_BRANCH="fix/restmemory-empty-deletion-${W##*-}"
A="$W/mormot2-original"
B="$W/mormot2-patch-b"
L="$W/labs-original"
LP="$W/labs-patch-b"
MISMATCH=0
finish() {
  local rc=$?
  trap - EXIT ERR
  set +e
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
     sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    blue "EVIDENCE: $RUN.tar.xz"
    cat "$RUN.tar.xz.sha256"
  else
    red "Evidence packaging failed; directory retained: $RUN"
    rc=1
  fi
  blue "Worktrees retained: $W"
  exit "$rc"
}
trap finish EXIT
blue '===== R5 PROVENANCE ====='
{
  date --iso-8601=seconds
  uname -srmo
  printf 'labs=%s\noriginal=%s\nbaseline=%s\nfpc=%s\nsqlite_dir=%s\nworktrees=%s\n' \
    "$(git -C "$ROOT" rev-parse HEAD)" "$(git -C "$UPSTREAM" rev-parse HEAD)" \
    "$BASE" "$("$FPC_BIN" -iV)" "${LD_LIBRARY_PATH:-}" "$W"
  printf 'sqlite_library=%s\nsqlite_version=%s\nsqlite_source_id=%s\n' "$SQLITE_LIB" "$SQLITE_VERSION" "$SQLITE_SOURCE_ID"
  sha256sum "$SQLITE_LIB"
  printf 'build_jobs=2\nruntime_jobs=1\n'
} | tee "$RUN/provenance.log"
blue '===== ISOLATED CHECKOUTS ====='
if ! git -C "$UPSTREAM" cat-file -e "$BASE^{commit}" 2>/dev/null; then
  git -C "$UPSTREAM" fetch --no-tags https://github.com/synopse/mORMot2.git "$BASE"
fi
git -C "$UPSTREAM" worktree add --detach "$A" "$BASE"
git -C "$UPSTREAM" worktree add -b "$CANDIDATE_BRANCH" "$B" "$BASE"
git -C "$ROOT" worktree add --detach "$L" "$(git -C "$ROOT" rev-parse HEAD)"
git -C "$ROOT" worktree add --detach "$LP" "$(git -C "$ROOT" rev-parse HEAD)"
# The released static support files can be local, outside Git.
# Copy only when the directory is absent; never replace tracked content.
for d in "$A" "$B"; do
  if [[ -d "$UPSTREAM/static/x86_64-linux" && ! -e "$d/static/x86_64-linux" ]]; then
    mkdir -p "$d/static"
    cp -aL -- "$UPSTREAM/static/x86_64-linux" "$d/static/x86_64-linux"
  fi
  git -C "$d" diff --quiet HEAD --
done
blue '===== PATCH B ====='
python3 - "$B/$SOURCE" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
data = p.read_bytes()
nl = b'\r\n' if b'\r\n' in data else b'\n'
start = data.index(b'function TRestStorageInMemory.TrackChangesAndFlush: boolean;')
end = data.index(b'function TRestStorageInMemory.GetJsonValues(', start)
body = data[start:end]
changes = [
    (
        b'     (fCount = 0) then',
        b'     ((fCount = 0) and (fTrackChangesDeletedCount = 0)) then',
    ),
    (
        b'      pEnd := @fValue[Count];',
        nl.join([b'      pEnd := p;',
                 b'      if Count <> 0 then',
                 b'        pEnd := @fValue[Count];']),
    ),
    (
        b"        log.Log(sllError, 'TrackChangesAndFlush: SendBatch error', self);",
        nl.join([b'        if log <> nil then',
                 b"          log.Log(sllError, 'TrackChangesAndFlush: SendBatch error', self)",
                 b'        else',
                 b"          logclass.Add.Log(sllError, 'TrackChangesAndFlush: SendBatch error', self);"]),
    ),
]
for old, new in changes:
    if body.count(old) != 1:
        raise SystemExit('Patch anchor mismatch; no write performed: ' + repr(old))
    body = body.replace(old, new, 1)
p.write_bytes(data[:start] + body + data[end:])
PY
# Preserve upstream CRLF and reject real trailing whitespace, not CR at EOL.
git -C "$B" -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol diff --check
[[ "$(git -C "$B" diff --name-only)" == "$SOURCE" ]]
git -C "$B" diff -- "$SOURCE" | tee "$RUN/patch-b.diff"
git -C "$B" add -- "$SOURCE"
git -C "$B" commit -m 'fix(orm): flush pending deletes when in-memory storage is empty'
PATCH="$(git -C "$B" rev-parse HEAD)"
[[ "$(git -C "$B" rev-parse HEAD^)" == "$BASE" ]]
[[ "$(git -C "$B" diff --name-only "$BASE" HEAD)" == "$SOURCE" ]]
git -C "$B" diff --quiet HEAD --
git -C "$B" format-patch -1 --stdout HEAD > "$RUN/patch-b.patch"
printf 'candidate=%s\ncandidate_branch=%s\n' "$PATCH" "$CANDIDATE_BRANCH" | tee -a "$RUN/provenance.log"
printf 'variant\tprobe\texit\tassertions\tfailed\texpected_failed\theap\tverdict\n' > "$RUN/results.tsv"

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
  if ! (cd "$d/compiler-cwd"; MORMOT_DIR="$dir" LAB_MORMOT_SHA="$revision" \
       bash "$labs/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1; then
    tail -n 60 "$d/build.log"
    red "Build failed: $variant"
    return 1
  fi
  sha256sum "$labs/build/labs/$LAB/$LAB" > "$d/binary.sha256"
  green "BUILD PASS: $variant"
}
# Only two independent builds in this targeted gate; each has its own checkout,
# units, binaries and linker cwd. No shared mutable compiler outputs.
SECONDS=0
(trap - EXIT ERR; build_variant original "$A" "$BASE" "$L") &
pid_a=$!
(trap - EXIT ERR; build_variant patch-b "$B" "$PATCH" "$LP") &
pid_b=$!
build_failed=0
wait "$pid_a" || build_failed=1
wait "$pid_b" || build_failed=1
printf 'build_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
(( build_failed == 0 )) || die 'One or both builds failed'
run_variant() {
  local variant="$1" L="$2" last_fail="$3" empty_fail="$4"
  sha256sum --check --status "$RUN/$variant/binary.sha256"
  run_probe "$variant" ordinary 11 0
  run_probe "$variant" issue3 6 "$last_fail"
  run_probe "$variant" empty-deletion 17 "$empty_fail"
  # Patch A is deliberately absent. These are negative controls for independence.
  run_probe "$variant" add-diagnostic 14 2
  run_probe "$variant" batch-diagnostic 14 2
  run_probe "$variant" issue3-failure 4 3
}
SECONDS=0
run_variant original "$L" 3 4
run_variant patch-b "$LP" 0 0
printf 'runtime_wall_seconds=%s\n' "$SECONDS" | tee -a "$RUN/provenance.log"
blue '===== COMPARISON ====='
cat "$RUN/results.tsv"
if (( MISMATCH )); then
  red 'R5 UNEXPECTED: inspect evidence; no qualification claim'
  exit 1
fi
green 'R5 PASS: expected empty-deletion correction; forced-ID and retry remain open in this independent candidate'
