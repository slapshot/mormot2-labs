#!/usr/bin/env bash
# Native suites only. External integration/oracles remain separate.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_BUILD_PROFILE=debug
export LAB_MEMORY_MANAGER=rtl
LABS=(01-oop-ownership 02-rtti-json 03-orm-sqlite 04-uuid-identities 05-transactions 07-agent-contracts 30-data-collections 30b-resident-identity 30c-unicode 31-compression 41-search-sort 42-ordered-index 43-priority-queue)
if (( $# > 0 )); then
  for candidate in "$@"; do
    [[ " ${LABS[*]} " == *" $candidate "* ]] || { echo "No registered native suite: $candidate" >&2; exit 2; }
  done
  LABS=("$@")
fi
for lab in "${LABS[@]}"; do
  bash "$ROOT/scripts/build-labs.sh" "$lab"
  out="$ROOT/build/labs/$lab"
  args=()
  case "$lab" in 30-*|30b-*|30c-*|31-*) args=(test);; esac
  rm -f "$out/heaptrc.log" "$out/test.log"
  (cd "$ROOT"; HEAPTRC="log=$out/heaptrc.log" timeout 180 "$out/$lab" "${args[@]}") 2>&1 | tee "$out/test.log"
  grep -Fq 'All tests passed successfully.' "$out/test.log"
  grep -Eq 'Total assertions failed for all test suits:[[:space:]]+0 / [1-9][0-9, .]*' "$out/test.log"
  grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$out/heaptrc.log"
  echo "PASS: $lab (native suite + HeapTrc)"
done
echo "PASS: ${#LABS[@]} native lab suites"
