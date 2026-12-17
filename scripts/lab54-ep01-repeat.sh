#!/usr/bin/env bash
# EP01-A6B: sequential repeatability, not a performance benchmark.
set -Eeuo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# == 2 ]] || { echo "Usage: $0 <official-checkout> <candidate-checkout>" >&2; exit 2; }
A="$(cd "$1" && pwd)"
B="$(cd "$2" && pwd)"
BASE=bf51968f4862d197727495dcf264783830fbb0d8
PATCH=cd41c08c4739c78323f93633b87a573a036bd2fc
[[ "$(git -C "$A" rev-parse HEAD)" == "$BASE" ]]
[[ "$(git -C "$B" rev-parse HEAD)" == "$PATCH" ]]
for repo in "$ROOT" "$A" "$B"; do
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || {
    echo "Dirty checkout: $repo" >&2; exit 1;
  }
done
FPC="${FPC_BIN:-fpc}"
[[ "$("$FPC" -iV)" == 3.2.5 ]]
[[ "$("$FPC" -iTP)-$("$FPC" -iTO)" == x86_64-linux ]]
command -v script >/dev/null
command -v flock >/dev/null
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl LAB_SQLITE_MODE=dynamic
export LAB_TEST_COLOR=always TERM=xterm-256color
unset NO_COLOR

E="$ROOT/build/evidence"
mkdir -p "$E/lab54"
exec 9>"$E/.lab54.lock"
flock -n 9 || { echo "Lab 54 collector already active" >&2; exit 1; }
OUT="$(mktemp -d "$E/lab54/$(date -u +%Y%m%dT%H%M%SZ)-ep01-a6b-XXXXXXXX")"
printf 'INCOMPLETE\n' > "$OUT/status.txt"
trap 'rc=$?; if (( rc != 0 )); then printf "FAIL exit=%s\n" "$rc" > "$OUT/status.txt"; fi; echo "EVIDENCE_DIR=$OUT"' EXIT
printf 'labs_sha=%s\nofficial_sha=%s\ncandidate_sha=%s\nfpc=%s\ntarget=x86_64-linux\nprofile=debug\nmemory_manager=rtl\nsqlite=dynamic\n' "$(git -C "$ROOT" rev-parse HEAD)" "$BASE" "$PATCH" "$("$FPC" -iV)" > "$OUT/metadata.txt"
printf 'lab\tmode\titeration\tassertions\tbinary_sha256\n' > "$OUT/results.tsv"
total=0
runs=0
for spec in '54c2-process-callbacks|10|13|EP01_RESULT|1' \
            '54c3-process-stream-isolation|10|40|EP01_A3_RESULT|2' \
            '54c4-process-pipe-drain|3|42|EP01_A4_RESULT|2' \
            '54c5-process-wait-lifecycle|10|60|EP01_A6_RESULT|4'; do
  IFS='|' read -r lab repeats assertions marker expected_lines <<< "$spec"
  for mode in official candidate; do
    if [[ "$mode" == official ]]; then UP="$A"; SHA="$BASE"; else UP="$B"; SHA="$PATCH"; fi
    DEST="$OUT/$lab/$mode"
    mkdir -p "$DEST"
    echo "===== BUILD $lab $mode ====="
    MORMOT_DIR="$UP" LAB_MORMOT_SHA="$SHA" bash "$ROOT/scripts/build-labs.sh" "$lab" > "$DEST/build.log" 2>&1 || { tail -60 "$DEST/build.log"; exit 1; }
    tail -4 "$DEST/build.log"
    bin="$ROOT/build/labs/$lab/$lab"
    hash="$(sha256sum "$bin" | cut -d ' ' -f1)"
    printf '%s\n' "$hash" > "$DEST/binary.sha256"
    for ((i=1; i<=repeats; i++)); do
      RUN="$DEST/run-$i"
      mkdir "$RUN"
      echo "===== $lab $mode $i/$repeats ====="
      [[ "$(sha256sum "$bin" | cut -d ' ' -f1)" == "$hash" ]]
      rc=0
      MORMOT_DIR="$UP" LAB_MORMOT_SHA="$SHA" LAB_EP01_EXPECT="$mode" \
      LAB_SKIP_BUILD=1 LAB_EVIDENCE_RUN_FILE="$RUN/run-path.txt" \
        bash "$ROOT/scripts/test-native.sh" "$lab" 2>&1 | tee "$RUN/console.log" || rc=$?
      if [[ -s "$RUN/run-path.txt" ]]; then
        IFS= read -r src < "$RUN/run-path.txt"
        for name in test.log test.ansi.log heaptrc.log; do
          if [[ -f "$src/$name" ]]; then cp -- "$src/$name" "$RUN/$name"; fi
        done
      fi
      (( rc == 0 )) || exit "$rc"
      [[ "$(sha256sum "$bin" | cut -d ' ' -f1)" == "$hash" ]]
      [[ "$(grep -Fxc "NATIVE_RESULT assertions=$assertions failed=0 cases_failed=0" "$RUN/test.log")" == 1 ]]
      [[ "$(grep -c "^$marker " "$RUN/test.log")" == "$expected_lines" ]]
      grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*$' "$RUN/heaptrc.log"
      if [[ "$lab" == 54c2-process-callbacks ]]; then
        if [[ "$mode" == official ]]; then
          grep -Fxq 'EP01_RESULT outcome=ZERO_WITH_TRUNCATED_OUTPUT wait=0 exit=0 captured_bytes=5 expected_bytes=11 marker=1 injected=1 wait_error=' "$RUN/test.log"
        else
          grep -Fxq 'EP01_RESULT outcome=REPORTED_EXCEPTION wait=-1 exit=0 captured_bytes=5 expected_bytes=11 marker=1 injected=1 wait_error=EExternalProcessCallback' "$RUN/test.log"
        fi
      else
        [[ "$(grep -c "^$marker mode=$mode " "$RUN/test.log")" == "$expected_lines" ]]
      fi
      printf '%s\t%s\t%s\t%s\t%s\n' "$lab" "$mode" "$i" "$assertions" "$hash" >> "$OUT/results.tsv"
      total=$((total + assertions))
      runs=$((runs + 1))
    done
  done
done
[[ "$runs" == 66 && "$total" == 2512 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A6B_RESULT runs=%s assertions=%s failed=0 heaptrc_pass=%s\n' "$runs" "$total" "$runs" | tee "$OUT/summary.txt"
