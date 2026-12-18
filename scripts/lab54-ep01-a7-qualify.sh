#!/usr/bin/env bash
# EP01-A7: official upstream callback-failure qualification (Linux/FPC 3.2.5).
# Historical A6B/A6C scripts and baseline checkouts are left unchanged.
set -Eeuo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="${1:-}"
[[ -n "$UPSTREAM" ]] || { echo "Usage: $0 <upstream-checkout-at-9f0c138b>" >&2; exit 2; }
UPSTREAM="$(cd "$UPSTREAM" && pwd)"
SHA=9f0c138b68c6442b9071a0a0fb7922990f5e6aa7
[[ "$(git -C "$UPSTREAM" rev-parse HEAD)" == "$SHA" ]] || {
  echo "Expected upstream commit $SHA" >&2; exit 1;
}
for repo in "$ROOT" "$UPSTREAM"; do
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || {
    echo "Dirty checkout: $repo" >&2; exit 1;
  }
done
FPC="${FPC_BIN:-fpc}"
[[ "$("$FPC" -iV)" == 3.2.5 ]]
[[ "$("$FPC" -iTP)-$("$FPC" -iTO)" == x86_64-linux ]]
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl LAB_SQLITE_MODE=dynamic
export LAB_TEST_COLOR=always TERM=xterm-256color
unset NO_COLOR
E="$ROOT/build/evidence/lab54"
mkdir -p "$E"
exec 9>"$ROOT/build/evidence/.lab54.lock"
flock -n 9 || { echo "Another Lab 54 evidence collector is active" >&2; exit 1; }
OUT="$(mktemp -d "$E/$(date -u +%Y%m%dT%H%M%SZ)-ep01-a7-XXXXXXXX")"
printf 'INCOMPLETE\n' > "$OUT/status.txt"
trap 'rc=$?; if (( rc != 0 )); then printf "FAIL exit=%s\n" "$rc" > "$OUT/status.txt"; fi; echo "EVIDENCE_DIR=$OUT"' EXIT
printf 'labs_sha=%s\nupstream_sha=%s\nfpc=%s\nprofile=debug\ntarget=x86_64-linux\n' \
  "$(git -C "$ROOT" rev-parse HEAD)" "$SHA" "$("$FPC" -iV)" > "$OUT/metadata.txt"
uname -srmo >> "$OUT/metadata.txt"
printf 'lab\titeration\tassertions\tbinary_sha256\n' > "$OUT/results.tsv"
total=0
runs=0
for spec in '54c2-process-callbacks|10|1' \
            '54c3-process-stream-isolation|10|2' \
            '54c4-process-pipe-drain|3|2' \
            '54c5-process-wait-lifecycle|10|4'; do
  IFS='|' read -r lab repeats markers <<< "$spec"
  DEST="$OUT/$lab"
  mkdir -p "$DEST"
  echo "===== BUILD $lab ====="
  MORMOT_DIR="$UPSTREAM" LAB_MORMOT_SHA="$SHA" \
    bash "$ROOT/scripts/build-labs.sh" "$lab" > "$DEST/build.log" 2>&1 || {
      tail -60 "$DEST/build.log"; exit 1;
    }
  bin="$ROOT/build/labs/$lab/$lab"
  hash="$(sha256sum "$bin" | cut -d ' ' -f1)"
  for ((i=1; i<=repeats; i++)); do
    RUN="$DEST/run-$i"
    mkdir -p "$RUN"
    echo "===== $lab $i/$repeats ====="
    [[ "$(sha256sum "$bin" | cut -d ' ' -f1)" == "$hash" ]]
    rc=0
    MORMOT_DIR="$UPSTREAM" LAB_MORMOT_SHA="$SHA" LAB_EP01_EXPECT=characterize \
      LAB_SKIP_BUILD=1 LAB_EVIDENCE_RUN_FILE="$RUN/run-path.txt" \
      bash "$ROOT/scripts/test-native.sh" "$lab" 2>&1 | tee "$RUN/console.log" || rc=$?
    [[ "$rc" == 0 ]] || exit "$rc"
    [[ -s "$RUN/run-path.txt" ]]
    IFS= read -r src < "$RUN/run-path.txt"
    for name in test.log test.ansi.log heaptrc.log; do
      [[ ! -f "$src/$name" ]] || cp -- "$src/$name" "$RUN/$name"
    done
    grep -Eq '^NATIVE_RESULT assertions=[0-9]+ failed=0 cases_failed=0
    [[ -s "$RUN/heaptrc.log" ]]
    grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*
    [[ "$(grep -c '^EP01_A7_RESULT ' "$RUN/test.log")" == "$markers" ]]
    assertions="$(sed -nE 's/^NATIVE_RESULT assertions=([0-9]+) failed=0 cases_failed=0$/\1/p' "$RUN/test.log")"
    [[ "$assertions" =~ ^[0-9]+$ ]]
    printf '%s\t%s\t%s\t%s\n' "$lab" "$i" "$assertions" "$hash" >> "$OUT/results.tsv"
    total=$((total + assertions))
    runs=$((runs + 1))
  done
done
[[ "$runs" == 33 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A7_RESULT runs=%s assertions=%s failed=0 heaptrc_pass=%s\n' "$runs" "$total" "$runs" | tee "$OUT/summary.txt"
 "$RUN/test.log"
    grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*$' "$RUN/heaptrc.log"
    [[ "$(grep -c '^EP01_A7_RESULT ' "$RUN/test.log")" == "$markers" ]]
    assertions="$(sed -nE 's/^NATIVE_RESULT assertions=([0-9]+) failed=0 cases_failed=0$/\1/p' "$RUN/test.log")"
    [[ "$assertions" =~ ^[0-9]+$ ]]
    printf '%s\t%s\t%s\t%s\n' "$lab" "$i" "$assertions" "$hash" >> "$OUT/results.tsv"
    total=$((total + assertions))
    runs=$((runs + 1))
  done
done
[[ "$runs" == 33 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A7_RESULT runs=%s assertions=%s failed=0 heaptrc_pass=%s\n' "$runs" "$total" "$runs" | tee "$OUT/summary.txt"
 "$RUN/heaptrc.log"
    [[ "$(grep -c '^EP01_A7_RESULT ' "$RUN/test.log")" == "$markers" ]]
    assertions="$(sed -nE 's/^NATIVE_RESULT assertions=([0-9]+) failed=0 cases_failed=0$/\1/p' "$RUN/test.log")"
    [[ "$assertions" =~ ^[0-9]+$ ]]
    printf '%s\t%s\t%s\t%s\n' "$lab" "$i" "$assertions" "$hash" >> "$OUT/results.tsv"
    total=$((total + assertions))
    runs=$((runs + 1))
  done
done
[[ "$runs" == 33 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A7_RESULT runs=%s assertions=%s failed=0 heaptrc_pass=%s\n' "$runs" "$total" "$runs" | tee "$OUT/summary.txt"
 "$RUN/test.log"
    grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*$' "$RUN/heaptrc.log"
    [[ "$(grep -c '^EP01_A7_RESULT ' "$RUN/test.log")" == "$markers" ]]
    assertions="$(sed -nE 's/^NATIVE_RESULT assertions=([0-9]+) failed=0 cases_failed=0$/\1/p' "$RUN/test.log")"
    [[ "$assertions" =~ ^[0-9]+$ ]]
    printf '%s\t%s\t%s\t%s\n' "$lab" "$i" "$assertions" "$hash" >> "$OUT/results.tsv"
    total=$((total + assertions))
    runs=$((runs + 1))
  done
done
[[ "$runs" == 33 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A7_RESULT runs=%s assertions=%s failed=0 heaptrc_pass=%s\n' "$runs" "$total" "$runs" | tee "$OUT/summary.txt"
