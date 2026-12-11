#!/usr/bin/env bash
# R4: qualify only the forced-ID MainEngineAdd correction.
# No push, reset, checkout of the operator's main tree, or product access.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="$(realpath "${MORMOT_DIR:-$HOME/MyProjects/Dev-Projects/pascal/mORMot2-upstream}")"
WORKTREES="${RESTMEMORY_WORKTREES:-$HOME/MyProjects/Dev-Projects/worktrees}"
BASE=d3eb95d0cfcc80f25f6093781800564858f46117
LAB=53e-restmemory-tracking
SOURCE=src/orm/mormot.orm.sqlite3.pas
EXPECTED_SQLITE='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
export FPC_BIN="$(command -v "${FPC_BIN:-fpc}")"
export LD_LIBRARY_PATH="${RESTMEMORY_SQLITE_LIB_DIR:-$HOME/.local/opt/sqlite-3.54.1/lib}"
export LAB_SQLITE_MODE=dynamic LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
[[ -x "$FPC_BIN" && "$("$FPC_BIN" -iV)" == 3.2.5 ]]
[[ -f "$LD_LIBRARY_PATH/libsqlite3.so" ]]
[[ -f "$UPSTREAM/$SOURCE" ]]
[[ "$(git -C "$UPSTREAM" rev-parse --show-toplevel)" == "$UPSTREAM" ]]
git -C "$UPSTREAM" diff --quiet HEAD -- src
git -C "$ROOT" diff --quiet HEAD --
git -C "$UPSTREAM" var GIT_AUTHOR_IDENT >/dev/null
git -C "$UPSTREAM" var GIT_COMMITTER_IDENT >/dev/null
mkdir -p "$WORKTREES" "$ROOT/build/evidence"
RUN="$(mktemp -d "$ROOT/build/evidence/RESTMEMORY-01G-R4-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
W="$(mktemp -d "$WORKTREES/restmemory-r4-XXXXXXXX")"
CANDIDATE_BRANCH="fix/restmemory-forced-id-${W##*-}"
A="$W/mormot2-original"
B="$W/mormot2-patch-a"
L="$W/labs"
MISMATCH=0
blue() { printf '\033[1;34m%s\033[0m\n' "$*"; }
green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red() { printf '\033[1;31m%s\033[0m\n' "$*"; }
finish() {
  local rc=$?
  trap - EXIT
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
blue '===== R4 PROVENANCE ====='
{
  date --iso-8601=seconds
  uname -srmo
  printf 'labs=%s\noriginal=%s\nbaseline=%s\nfpc=%s\nsqlite_dir=%s\nworktrees=%s\n' \
    "$(git -C "$ROOT" rev-parse HEAD)" "$(git -C "$UPSTREAM" rev-parse HEAD)" \
    "$BASE" "$("$FPC_BIN" -iV)" "$LD_LIBRARY_PATH" "$W"
  sha256sum "$(realpath "$LD_LIBRARY_PATH/libsqlite3.so")"
} | tee "$RUN/provenance.log"
blue '===== ISOLATED CHECKOUTS ====='
if ! git -C "$UPSTREAM" cat-file -e "$BASE^{commit}" 2>/dev/null; then
  git -C "$UPSTREAM" fetch --no-tags https://github.com/synopse/mORMot2.git "$BASE"
fi
git -C "$UPSTREAM" worktree add --detach "$A" "$BASE"
git -C "$UPSTREAM" worktree add -b "$CANDIDATE_BRANCH" "$B" "$BASE"
git -C "$ROOT" worktree add --detach "$L" "$(git -C "$ROOT" rev-parse HEAD)"
# The released static support files can be local, outside Git.
# Copy only when the directory is absent; never replace tracked content.
for d in "$A" "$B"; do
  if [[ -d "$UPSTREAM/static/x86_64-linux" && ! -e "$d/static/x86_64-linux" ]]; then
    mkdir -p "$d/static"
    cp -aL -- "$UPSTREAM/static/x86_64-linux" "$d/static/x86_64-linux"
  fi
  git -C "$d" diff --quiet HEAD --
done
blue '===== PATCH A ====='
python3 - "$B/$SOURCE" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
data = p.read_bytes()
nl = b'\r\n' if b'\r\n' in data else b'\n'
old = nl.join([
    b'  if InternalExecute(sql, true, nil, nil, nil, PInt64(@result)) then',
    b'    InternalUpdateEvent(oeAdd, TableModelIndex, result, SentData, nil, nil);',
])
new = old[:-1] + nl + b'  else' + nl + b'    result := 0;'
start = data.index(b'function TRestOrmServerDB.MainEngineAdd(')
end = data.index(b'procedure InternalRTreeIn(', start)
body = data[start:end]
if body.count(old) != 1 or data.count(old) != 1:
    raise SystemExit('Patch anchor mismatch; no write performed')
p.write_bytes(data[:start] + body.replace(old, new, 1) + data[end:])
PY
git -C "$B" diff --check
[[ "$(git -C "$B" diff --name-only)" == "$SOURCE" ]]
git -C "$B" diff -- "$SOURCE" | tee "$RUN/patch-a.diff"
git -C "$B" add -- "$SOURCE"
git -C "$B" commit -m 'fix(orm): return zero when explicit-ID SQLite insert fails'
PATCH="$(git -C "$B" rev-parse HEAD)"
[[ "$(git -C "$B" rev-parse HEAD^)" == "$BASE" ]]
[[ "$(git -C "$B" diff --name-only "$BASE" HEAD)" == "$SOURCE" ]]
git -C "$B" diff --quiet HEAD --
git -C "$B" format-patch -1 --stdout HEAD > "$RUN/patch-a.patch"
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
run_variant() {
  local variant="$1" dir="$2" revision="$3" add_fail="$4"
  mkdir -p "$RUN/$variant"
  blue "===== BUILD $variant: $revision ====="
  if ! MORMOT_DIR="$dir" LAB_MORMOT_SHA="$revision" \
       bash "$L/scripts/build-labs.sh" "$LAB" > "$RUN/$variant/build.log" 2>&1; then
    tail -n 60 "$RUN/$variant/build.log"
    red "Build failed: $variant"
    return 1
  fi
  sha256sum "$L/build/labs/$LAB/$LAB" > "$RUN/$variant/binary.sha256"
  run_probe "$variant" ordinary 11 0
  run_probe "$variant" add-diagnostic 14 "$add_fail"
  run_probe "$variant" batch-diagnostic 14 "$add_fail"
  run_probe "$variant" issue3 6 3
  run_probe "$variant" issue3-failure 4 3
}
run_variant original "$A" "$BASE" 2
run_variant patch-a "$B" "$PATCH" 0
blue '===== COMPARISON ====='
cat "$RUN/results.tsv"
if (( MISMATCH )); then
  red 'R4 UNEXPECTED: inspect evidence; no qualification claim'
  exit 1
fi
green 'R4 PASS: expected A/B pattern; final deletion and retry remain open'
