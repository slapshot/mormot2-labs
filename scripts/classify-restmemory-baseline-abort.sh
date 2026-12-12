#!/usr/bin/env bash
# Recognize ONLY the two observed short baseline suites; never accept arbitrary AVs.
set -euo pipefail
[[ $# == 4 ]] || exit 2
variant="$1" mode="$2" rc="$3" log="$4"
[[ "$variant" == upstream && "$rc" == 1 && -f "$log" ]] || exit 1
[[ "$(grep -c '^! Raised ' "$log" || true)" == 1 ]] || exit 1
grep -Fxq '! Raised EAccessViolation: Access violation' "$log" || exit 1
grep -Fxq '! Some tests FAILED: please correct the code.' "$log" || exit 1
case "$mode" in
  engine-mask)
    grep -Fxq 'NATIVE_RESULT assertions=13 failed=3 cases_failed=4' "$log" || exit 1
    grep -Fq 'Json update and union: #7 Exact EngineUpdate dirty mask' "$log" || exit 1
    grep -Fq '! Engine mask tests - Json update and union' "$log" || exit 1
    grep -Fq 'Untracked update: 5 assertions passed' "$log" || exit 1 ;;
  mask-diagnostic)
    grep -Fxq 'NATIVE_RESULT assertions=81 failed=10 cases_failed=11' "$log" || exit 1
    grep -Fq 'Resident tracking: #30 Exact resident dirty mask' "$log" || exit 1
    grep -Fq '! Mask diagnostic tests - Resident tracking' "$log" || exit 1
    grep -Fq 'DIAG_BATCH_EXCEPTION ESqlite3Exception: Error SQLITE_ERROR (1) [update LabMemoryItem set  where RowID=?]' "$log" || exit 1
    grep -Fq 'Parse and intersect: 30 assertions passed' "$log" || exit 1
    grep -Fq 'Explicit batch encoding: 21 assertions passed' "$log" || exit 1 ;;
  *) exit 1 ;;
esac
