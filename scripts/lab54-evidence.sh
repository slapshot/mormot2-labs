#!/usr/bin/env bash
# Lab 54 evidence collector: private raw runs, reviewed summaries in Git.
set -Eeuo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="$ROOT/build/evidence"
PRIVATE="$BASE/lab54"
PUBLIC="$ROOT/docs/evidence/lab54"
usage() { echo "Usage: $0 run <registered-54-lab> | archive [public|private]" >&2; exit 2; }
mode="${1:-}"
case "$mode" in
  run) [[ $# == 2 && "$2" =~ ^54[a-z0-9]*(-[a-z0-9]+)+$ ]] || usage ;;
  archive) [[ $# -le 2 && "${2:-private}" =~ ^(public|private)$ ]] || usage ;;
  *) usage ;;
esac
mkdir -p "$PRIVATE"
exec 9>"$BASE/.lab54.lock"
flock -n 9 || { echo "Lab 54 collector already active" >&2; exit 1; }
case "$mode" in
run)
  lab="$2"
  : "${MORMOT_DIR:?Set MORMOT_DIR to the official mORMot2 checkout}"
  export MORMOT_DIR="$(cd "$MORMOT_DIR" && pwd)"
  grep -Fq "$lab|" "$ROOT/scripts/native-suites.txt" || usage
  fpc="${FPC_BIN:-fpc}"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  record="$(mktemp -d "$PRIVATE/$stamp-$lab-XXXXXXXX")"
  printf 'INCOMPLETE\n' > "$record/status.txt"
  export LAB_EVIDENCE_RUN_FILE="$record/run-path.txt"
  export LAB_SKIP_BUILD=0
  color="${LAB_TEST_COLOR:-auto}"
  if [[ "$color" == auto ]]; then
    if [[ -t 1 && ! -v NO_COLOR && -n "${TERM:-}" && "$TERM" != dumb ]] &&
       command -v script >/dev/null 2>&1; then color=always; else color=never; fi
  fi
  export LAB_TEST_COLOR="$color"
  labs_sha="$(git -C "$ROOT" rev-parse HEAD)"
  mormot_sha="$(git -C "$MORMOT_DIR" rev-parse HEAD)"
  compiler="$("$fpc" -iV)"
  target="$("$fpc" -iTP)-$("$fpc" -iTO)"
  labs_state=clean; mormot_state=clean
  [[ -z "$(git -C "$ROOT" status --porcelain)" ]] || labs_state=dirty
  [[ -z "$(git -C "$MORMOT_DIR" status --porcelain)" ]] || mormot_state=dirty
  {
    printf 'utc_start=%s\nlab=%s\n' "$stamp" "$lab"
    printf 'labs_sha=%s\nlabs_tree=%s\n' "$labs_sha" "$labs_state"
    printf 'mormot_sha=%s\nmormot_tree=%s\n' "$mormot_sha" "$mormot_state"
    printf 'fpc=%s\ntarget=%s\nprofile=debug\nmemory_manager=rtl\nsqlite=%s\n' "$compiler" "$target" "${LAB_SQLITE_MODE:-dynamic}"
    printf 'color=%s\nfresh_build=1\n' "$color"
  } > "$record/metadata.txt"
  git -C "$ROOT" status --porcelain > "$record/labs-status.txt"
  git -C "$MORMOT_DIR" status --porcelain > "$record/mormot-status.txt"
  echo "===== EVIDENCE RUN $lab ====="
  set +e
  bash "$ROOT/scripts/test-native.sh" "$lab" 2>&1 | tee "$record/console.log"
  statuses=("${PIPESTATUS[@]}")
  set -e
  rc="${statuses[0]}"
  if (( statuses[1] != 0 )); then rc="${statuses[1]}"; fi
  if [[ -s "$LAB_EVIDENCE_RUN_FILE" ]]; then
    IFS= read -r run < "$LAB_EVIDENCE_RUN_FILE"
    for name in test.log test.ansi.log heaptrc.log; do
      if [[ -f "$run/$name" ]]; then cp -- "$run/$name" "$record/$name"; fi
    done
    find "$run" -maxdepth 1 -type d -name 'fixture-*' -printf '%f\n' > "$record/residual-fixtures.txt"
  fi
  if (( rc == 0 )) && [[ ! -s "$record/test.log" || ! -s "$record/heaptrc.log" ]]; then
    echo "Missing expected evidence" >&2; rc=1
  fi
  if [[ -s "$record/residual-fixtures.txt" ]] && (( rc == 0 )); then
    echo "Residual fixture directories" >&2; rc=1
  fi
  outcome=FAIL; if (( rc == 0 )); then outcome=PASS; fi
  if [[ -s "$record/test.log" ]]; then
    # Keep only strictly numeric machine-readable result in the public candidate.
    grep -E '^NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+$' "$record/test.log" > "$record/native-result.txt" || :
  fi
  printf '%s\n' "$outcome" > "$record/status.txt"
  printf 'exit_code=%s\nutc_end=%s\n' "$rc" "$(date -u +%FT%TZ)" >> "$record/metadata.txt"
  if [[ -f "$ROOT/build/labs/$lab/$lab" && -s "$LAB_EVIDENCE_RUN_FILE" ]]; then
    sha256sum "$ROOT/build/labs/$lab/$lab" | cut -d ' ' -f1 > "$record/binary.sha256"
  fi
  {
    printf '# %s — %s\n\n' "$lab" "$stamp"
    printf 'Harness outcome: %s (exit %s). Review method counts and contract coverage separately.\n\n' "$outcome" "$rc"
    printf '    labs_sha=%s\n    labs_tree=%s\n    mormot_sha=%s\n    mormot_tree=%s\n' "$labs_sha" "$labs_state" "$mormot_sha" "$mormot_state"
    printf '    fpc=%s\n    target=%s\n    profile=debug\n    memory_manager=rtl\n    sqlite=%s\n' "$compiler" "$target" "${LAB_SQLITE_MODE:-dynamic}"
    if [[ -s "$record/native-result.txt" ]]; then sed 's/^/    /' "$record/native-result.txt"; fi
    if [[ -s "$record/binary.sha256" ]]; then printf '    binary_sha256=%s\n' "$(cat "$record/binary.sha256")"; fi
    printf '\nRaw evidence is private. This candidate requires review before publication.\n'
  } > "$record/public-summary.md"
  printf 'EVIDENCE_DIR=%s\nPUBLIC_SUMMARY_CANDIDATE=%s\n' "$record" "$record/public-summary.md"
  exit "$rc"
  ;;
archive)
  scope="${2:-private}"
  source="$PRIVATE"
  if [[ "$scope" == public ]]; then source="$PUBLIC"; fi
  [[ -d "$source" ]] || { echo "Evidence source not found" >&2; exit 1; }
  archive="$BASE/lab54-$scope-$(date -u +%Y%m%dT%H%M%SZ).tar.xz"
  [[ ! -e "$archive" && ! -e "$archive.sha256" ]] || { echo "Archive already exists" >&2; exit 1; }
  tmp="$(mktemp "$BASE/.lab54-archive-XXXXXXXX")"
  trap 'rm -f -- "$tmp"' EXIT
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -cJf "$tmp" -C "$(dirname "$source")" "$(basename "$source")"
  mv -- "$tmp" "$archive"
  (cd "$BASE"; sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256"; sha256sum -c "$(basename "$archive").sha256")
  printf 'ARCHIVE=%s\nSHA256=%s\n' "$archive" "$archive.sha256"
  ;;
esac
