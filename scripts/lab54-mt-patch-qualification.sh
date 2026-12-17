#!/usr/bin/env bash
# MT01/MT02/MT03 A/B qualification. Expected-negative fixtures are isolated.
set -Eeuo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# == 2 ]] || { echo "Usage: $0 <official|atomic|context|reporting> <checkout>" >&2; exit 2; }
PROFILE="$1"
export LAB_PATCH_PROFILE="$PROFILE"
export MORMOT_DIR="$(cd "$2" && pwd)"
case "$PROFILE" in
  official) LAB_MORMOT_SHA=bf51968f4862d197727495dcf264783830fbb0d8 ;;
  atomic) LAB_MORMOT_SHA=5256b456c529bb7e73c046fde86b174e89de870a ;;
  context) LAB_MORMOT_SHA=e2d3e501214bef195c6908c0b911e5858e8348d1 ;;
  reporting) LAB_MORMOT_SHA=fb7f175d1e6ad398e6a66dda417a6ceef5a192c9 ;;
  *) echo "Unknown profile: $PROFILE" >&2; exit 2 ;;
esac
export LAB_MORMOT_SHA
export LAB_MT01_STRICT=1
[[ "$PROFILE" != official ]] || export LAB_MT01_STRICT=0
EXPECT_CONTEXT=0
[[ "$PROFILE" != context && "$PROFILE" != reporting ]] || EXPECT_CONTEXT=1
[[ "$(git -C "$MORMOT_DIR" rev-parse HEAD)" == "$LAB_MORMOT_SHA" ]] || { echo 'Wrong framework pin' >&2; exit 2; }
for repo in "$ROOT" "$MORMOT_DIR"; do
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || { echo "Dirty checkout: $repo" >&2; exit 2; }
done
FPC="${FPC_BIN:-fpc}"
[[ "$("$FPC" -iV)" == 3.2.5 && "$("$FPC" -iTP)-$("$FPC" -iTO)" == x86_64-linux ]] || { echo 'Expected FPC 3.2.5 x86_64-linux' >&2; exit 2; }
for tool in script flock timeout sha256sum xz tar; do command -v "$tool" >/dev/null; done
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl LAB_SQLITE_MODE=dynamic
export TERM=xterm-256color SHELL=/bin/bash LAB_TEST_COLOR=always
unset NO_COLOR HEAPTRC
E="$ROOT/build/evidence"
mkdir -p "$E/lab54"
exec 9>"$E/.lab54.lock"
flock -n 9 || { echo 'Lab54 collector already active' >&2; exit 1; }
OUT="$(mktemp -d "$E/lab54/$(date -u +%Y%m%dT%H%M%SZ)-mtpatch-$PROFILE-XXXXXXXX")"
printf 'INCOMPLETE\n' > "$OUT/status.txt"
finish() {
  local rc=$? label=analysis archive
  trap - EXIT
  if (( rc != 0 )); then label=failure; printf 'FAIL exit=%s\n' "$rc" > "$OUT/status.txt"; fi
  archive="$E/LAB54-MTPATCH-$(basename "$OUT")-$label.tar.xz"
  if ! tar -C "$OUT" -cJf "$archive" . || ! xz -t "$archive" || ! (cd "$E"; sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256"); then
    echo 'Evidence archive failed; see local directory' >&2; rc=1
  else
    printf 'ARCHIVE=%s\nCHECKSUM=%s.sha256\n' "$archive" "$archive"
  fi
  echo "EVIDENCE_DIR=$OUT"
  exit "$rc"
}
trap finish EXIT
trap 'printf "ERROR line=%s command=%s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR
heading() { printf '\033[1;36m%s\033[0m\n' "$*"; }
printf 'labs_sha=%s\nmormot_sha=%s\nfpc=%s\ntarget=x86_64-linux\nprofile=debug\n' "$(git -C "$ROOT" rev-parse HEAD)" "$LAB_MORMOT_SHA" "$("$FPC" -iV)" > "$OUT/metadata.txt"
printf 'patch_profile=%s\n' "$PROFILE" >> "$OUT/metadata.txt"
lscpu > "$OUT/cpu.txt"
H1=54h1-native-concurrent-assertions
H4=54h4-native-concurrent-failures
H5=54h5-native-worker-errors
F=54f-native-negative-runner
H6=54h6-native-task-context
mkdir "$OUT/builds" "$OUT/runs"
printf 'lab\tbuild_ms\tsha256\n' > "$OUT/builds.tsv"
for lab in "$H1" "$H4" "$H5" "$F" "$H6"; do
  heading "===== BUILD $lab ====="
  start=$(date +%s%N)
  bash "$ROOT/scripts/build-labs.sh" "$lab" > "$OUT/builds/$lab.log" 2>&1 || { tail -60 "$OUT/builds/$lab.log"; exit 1; }
  end=$(date +%s%N)
  tail -4 "$OUT/builds/$lab.log"
  sha256sum "$ROOT/build/labs/$lab/$lab" > "$OUT/builds/$lab.sha256"
  printf '%s\t%s\t%s\n' "$lab" "$(((end-start)/1000000))" "$(cut -d ' ' -f1 "$OUT/builds/$lab.sha256")" >> "$OUT/builds.tsv"
done
printf 'lab\tmode\tworkers\ttrial\trc\tassertions\tfailed\tentries\twall_ms\tclassification\n' > "$OUT/results.tsv"
run_case() (
  set -euo pipefail
  local lab="$1" mode="$2" workers="$3" trial="$4" dir bin cmd rc=0 start end wall a f e result actual expected n i j
  local limit=60 classification=EXPECTED method
  dir="$OUT/runs/$lab-$mode-w$workers-r$trial"
  mkdir "$dir"
  cd "$dir"
  bin="$ROOT/build/labs/$lab/$lab"
  sha256sum -c "$OUT/builds/$lab.sha256" >/dev/null
  export LAB_NEG_MODE="$mode" LAB_H4_WORKERS="$workers" HEAPTRC="log=$dir/heaptrc.log"
  [[ "$mode" != external-timeout ]] || limit=2
  printf -v cmd '%q ' timeout --kill-after=3 "$limit" "$bin"
  heading "===== $lab $mode workers=$workers trial=$trial ====="
  start=$(date +%s%N)
  script --quiet --return --flush --command "exec $cmd" /dev/null </dev/null > test.ansi.log 2>&1 || rc=$?
  end=$(date +%s%N)
  wall=$(((end-start)/1000000))
  sed -E $'s/\033\\[[0-9;]*m//g;s/\r+$//' test.ansi.log > test.log
  cat test.ansi.log
  printf '%s\n' "$rc" > exit-code.txt
  if [[ "$mode" == external-timeout ]]; then
    [[ "$rc" == 124 ]]
    grep -Fq 'F_EXTERNAL_READY' test.log
    ! grep -q '^NATIVE_RESULT ' test.log || exit 1
    a=NA; f=NA; e=NA; classification=WATCHDOG_EXPECTED
  else
    [[ "$rc" == 0 || "$rc" == 1 ]]
    result=$(grep -E '^NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+$' test.log)
    [[ "$result" =~ ^NATIVE_RESULT\ assertions=([0-9]+)\ failed=([0-9]+)\ cases_failed=([0-9]+)$ ]]
    a=${BASH_REMATCH[1]}; f=${BASH_REMATCH[2]}; e=${BASH_REMATCH[3]}
    [[ "$(grep -c '^NEG_ENTRY|' test.log || true)" == "$e" ]]
    grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*$' heaptrc.log
    if (( a > 0 && f == 0 && e == 0 )); then [[ "$rc" == 0 ]]; else [[ "$rc" == 1 ]]; fi
    case "$lab" in
      "$H1")
        [[ "$rc/$f/$e" == 0/0/0 ]]
        [[ "$(grep -c '^MT01_RESULT ' test.log)" == 11 ]]
        grep -Fq 'outcome=CALLER_AGGREGATION' test.log
        if [[ "$PROFILE" != official ]]; then
          [[ "$a" == 4300230 ]]
          [[ "$(grep -c '^MT01_RESULT .*outcome=EXACT$' test.log)" == 10 ]]
        fi
        classification=COUNTER_CHARACTERIZED ;;
      "$H4")
        n=$((workers*4))
        grep -Eq "MT04_RESULT workers=$workers valid=1 executed=$((workers*1000)) injected=$n( |$)" test.log
        expected=$(for ((i=1;i<=workers;i++)); do for j in 250 500 750 1000; do printf 'H4_FAIL_%s_%s\n' "$i" "$j"; done; done | LC_ALL=C sort)
        actual=$(grep '^NEG_ENTRY|' test.log | cut -d '|' -f3- | LC_ALL=C sort || true)
        [[ "$rc" == 1 && "$f" == "$n" && "$e" == "$n" && "$actual" == "$expected" ]]
        method=''
        if (( EXPECT_CONTEXT )); then method='Concurrent failures'; fi
        [[ "$(grep '^NEG_ENTRY|' test.log | cut -d '|' -f2 | LC_ALL=C sort -u)" == "$method" ]]
        if [[ "$PROFILE" != official ]]; then
          [[ "$a" == "$((workers*1000+2))" ]]
          grep -Fq "observed_checks=$((workers*1000)) observed_failures=$n " test.log
        fi
        classification=FAILURES_ACCOUNTED
        ;;
      "$H5")
        grep -Fq "MT05_RESULT mode=$mode reached=1 finalized=1 " test.log
        case "$mode" in
          forced-raise|pool-raise)
            if [[ "$PROFILE" == reporting ]]; then
              [[ "$rc/$f/$e" == 1/1/1 ]]
              grep -Fxq 'NEG_ENTRY|Worker error|Worker exception EInjectedWorker: H5_RAISE' test.log
              if [[ "$mode" == forced-raise ]]; then [[ "$a" == 2 ]]; else [[ "$a" == 3 ]]; fi
              classification=REPORTED_WORKER_EXCEPTION
            else
              [[ "$rc/$f/$e" == 0/0/0 ]]
              classification=UNREPORTED_WORKER_EXCEPTION
            fi ;;
          inline-raise) [[ "$rc/$a/$f/$e" == 1/0/0/1 ]]; grep -Fxq 'NEG_ENTRY|Worker error|EInjectedWorker: H5_RAISE' test.log ;;
          forced-caught|pool-caught) [[ "$rc/$f/$e" == 1/1/1 ]]; grep -Fq 'caught=1' test.log; grep -Fxq 'NEG_ENTRY|Worker error|H5_CAUGHT' test.log ;;
          forced-check|pool-check)
            [[ "$rc/$f/$e" == 1/1/1 ]]
            method=''
            if (( EXPECT_CONTEXT )); then method='Worker error'; fi
            grep -Fxq "NEG_ENTRY|$method|H5_DIRECT" test.log ;;
          *) exit 2 ;;
        esac ;;
      "$H6")
        [[ "$rc/$f/$e" == 1/5/5 ]]
        grep -Fq 'MT06_RESULT valid=1 completed=4 ' test.log
        grep -Fxq 'NEG_ENTRY|BReleaseAndReuse|H6_CALLER_B' test.log
        method=''
        if (( EXPECT_CONTEXT )); then method='AFirstSchedule'; fi
        grep -Fxq "NEG_ENTRY|$method|H6_LATE_FORCED" test.log
        grep -Fxq "NEG_ENTRY|$method|H6_LATE_POOL" test.log
        method=''
        if (( EXPECT_CONTEXT )); then method='BReleaseAndReuse'; fi
        grep -Fxq "NEG_ENTRY|$method|H6_FRESH_FORCED" test.log
        grep -Fxq "NEG_ENTRY|$method|H6_FRESH_POOL" test.log
        if [[ "$PROFILE" != official ]]; then [[ "$a" == 12 ]]; fi
        classification=TASK_CONTEXT_CHECKED ;;
      "$F")
        case "$mode" in
          setup) expected='setup=1 body=0 methodcleanup=0 cleanup=2' ;;
          unmatched) expected='setup=0 body=0 methodcleanup=0 cleanup=1' ;;
          *) expected='setup=1 body=1 methodcleanup=1 cleanup=2' ;;
        esac
        grep -Fq "F_RESULT mode=$mode $expected " test.log
        case "$mode" in
          positive) [[ "$rc/$a/$f/$e" == 0/1/0/0 ]] ;;
          false) [[ "$rc/$a/$f/$e" == 1/1/1/1 ]] ;;
          raise|setup) [[ "$rc/$a/$f/$e" == 1/0/0/1 ]] ;;
          cleanup) [[ "$rc/$a/$f/$e" == 1/1/0/1 ]] ;;
          zero|unmatched) [[ "$rc/$a/$f/$e" == 1/0/0/0 ]] ;;
          pool-timeout) [[ "$rc/$a/$f/$e" == 1/2/1/1 ]]; grep -Fq 'wait_ready=1 wait_done=1' test.log ;;
          *) exit 2 ;;
        esac ;;
      *) exit 2 ;;
    esac
  fi
  sha256sum -c "$OUT/builds/$lab.sha256" >/dev/null
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$lab" "$mode" "$workers" "$trial" "$rc" "$a" "$f" "$e" "$wall" "$classification" >> "$OUT/results.tsv"
  printf 'PASS\n' > status.txt
  printf '\033[1;32mOBSERVED %s rc=%s wall_ms=%s\033[0m\n' "$classification" "$rc" "$wall"
)
run_case "$H1" counter 1 1
for workers in 1 2 4 8; do for trial in 1 2 3; do run_case "$H4" concurrent "$workers" "$trial"; done; done
run_case "$H6" context 1 1
for mode in inline-raise forced-raise pool-raise forced-caught pool-caught forced-check pool-check; do run_case "$H5" "$mode" 1 1; done
for mode in positive false raise zero setup cleanup unmatched pool-timeout external-timeout; do run_case "$F" "$mode" 1 1; done
[[ "$(wc -l < "$OUT/results.tsv")" == 31 ]]
[[ "$(find "$OUT/runs" -name status.txt -type f | wc -l)" == 30 ]]
printf 'MTPATCH_RESULT profile=%s runs=30 heaptrc_gates=29 watchdog_runs=1\n' "$PROFILE" | tee "$OUT/summary.txt"
printf 'PASS\n' > "$OUT/status.txt"
