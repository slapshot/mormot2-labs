#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABS=(41-search-sort 42-ordered-index 43-priority-queue)
if (( $# > 1 )); then exit 2; fi
if (( $# == 1 )); then
  case "$1" in 41-search-sort|42-ordered-index|43-priority-queue) LABS=("$1");; *) exit 2;; esac
fi
for lab in "${LABS[@]}"; do
  bash "$ROOT/scripts/build-labs.sh" "$lab"
  out="$ROOT/build/labs/$lab"
  rm -f "$out/heaptrc.log"
  (cd "$out"; HEAPTRC="log=$out/heaptrc.log" "./$lab") 2>&1 | tee "$out/test.log"
  grep -Eq '(^|[[:space:]])0[[:space:]]+unfreed memory blocks' "$out/heaptrc.log" || { echo "HeapTrc gate failed: $lab" >&2; exit 1; }
done
echo 'PASS: algorithms and HeapTrc'
