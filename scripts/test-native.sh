#!/usr/bin/env bash
# No network listeners, production databases or Python in native suites.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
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
  (cd "$run"; HEAPTRC="log=$run/heaptrc.log" timeout 180 "$out/$lab" "${args[@]}") 2>&1 | tee "$run/test.log"
  grep -Fq 'All tests passed successfully.' "$run/test.log"
  grep -Eq 'Total assertions failed for all test suits:[[:space:]]+0 / [1-9][0-9, .]*' "$run/test.log"
  grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$run/heaptrc.log"
  echo "PASS: $lab (native suite + HeapTrc)"
done
echo "PASS: ${#LABS[@]} native lab suites"
