#!/usr/bin/env bash
# No network listeners, production databases or Python in native suites.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
# Preserve mORMot2's own ANSI colors through a pseudo-terminal when requested.
# auto respects a real terminal and NO_COLOR; always is an explicit override.
color=0
case "${LAB_TEST_COLOR:-auto}" in
  auto)
    if [[ -t 1 && ! -v NO_COLOR && -n "${TERM:-}" && "$TERM" != dumb ]]; then
      if command -v script >/dev/null 2>&1; then color=1; fi
    fi
    ;;
  always)
    command -v script >/dev/null 2>&1 || {
      echo "LAB_TEST_COLOR=always requires util-linux script" >&2
      exit 2
    }
    color=1
    ;;
  never) ;;
  *) echo "Invalid LAB_TEST_COLOR (expected auto, always or never)" >&2; exit 2 ;;
esac
declare -A MODES
LABS=()
while IFS='|' read -r lab mode; do
  [[ -n "$lab" ]] || continue
  MODES["$lab"]="$mode"
  LABS+=("$lab")
done < "$ROOT/scripts/native-suites.txt"
if (( $# > 0 )); then
  for candidate in "$@"; do
    [[ -n "$candidate" && -v "MODES[$candidate]" ]] || { echo "No registered native suite: $candidate" >&2; exit 2; }
  done
  LABS=("$@")
fi
for lab in "${LABS[@]}"; do
  out="$ROOT/build/labs/$lab"
  if [[ "${LAB_SKIP_BUILD:-0}" != 1 ]]; then
    bash "$ROOT/scripts/build-labs.sh" "$lab"
  fi
  [[ -x "$out/$lab" ]] || { echo "Missing native binary: $lab" >&2; exit 1; }
  args=()
  case "${MODES[$lab]}" in
    none) ;;
    test) args=(test);;
    templates) args=(test "$ROOT/labs/$lab/templates");;
    *) echo "Invalid suite mode" >&2; exit 2;;
  esac
  mkdir -p "$out/runs"
  run="$(mktemp -d "$out/runs/run-XXXXXXXX")"
  # Keep all generated databases, logs and test metadata under ignored build/.
  if (( color )); then
    # script uses $SHELL; force Bash for its %q quoting, including spaces in paths.
    printf -v cmd '%q ' timeout 180 "$out/$lab" "${args[@]}"
    rc=0
    (
      cd "$run"
      export HEAPTRC="log=$run/heaptrc.log" SHELL=/bin/bash
      if [[ "${LAB_TEST_COLOR:-auto}" == always ]]; then
        unset NO_COLOR
        export TERM=xterm-256color
      fi
      script --quiet --return --flush --command "exec $cmd" /dev/null </dev/null
    ) 2>&1 | tee "$run/test.ansi.log" || rc=$?
    # Keep raw terminal output, plus a clean log for stable machine checks.
    sed -E 
  grep -Fq 'All tests passed successfully.' "$run/test.log"
  grep -Eq 'Total assertions failed for all test suits:[[:space:]]+0 / [1-9][0-9, .]*' "$run/test.log"
  grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$run/heaptrc.log"
  echo "PASS: $lab (native suite + HeapTrc)"
done
echo "PASS: ${#LABS[@]} native lab suites"
s/\033\\[[0-9;]*m//g;s/\r+$//' "$run/test.ansi.log" > "$run/test.log"
    if (( rc != 0 )); then exit "$rc"; fi
  else
    (cd "$run"; HEAPTRC="log=$run/heaptrc.log" timeout 180 "$out/$lab" "${args[@]}") 2>&1 | tee "$run/test.log"
  fi
  grep -Fq 'All tests passed successfully.' "$run/test.log"
  grep -Eq 'Total assertions failed for all test suits:[[:space:]]+0 / [1-9][0-9, .]*' "$run/test.log"
  grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$run/heaptrc.log"
  echo "PASS: $lab (native suite + HeapTrc)"
done
echo "PASS: ${#LABS[@]} native lab suites"
