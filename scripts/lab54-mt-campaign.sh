#!/usr/bin/env bash
# Lab 54H/I independent native concurrency campaign. Linux/FPC only.
set -Eeuo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $# == 1 ]] || { echo "Usage: $0 <official-checkout>" >&2; exit 2; }
export MORMOT_DIR="$(cd "$1" && pwd)"
export LAB_MORMOT_SHA=bf51968f4862d197727495dcf264783830fbb0d8
[[ "$(git -C "$MORMOT_DIR" rev-parse HEAD)" == "$LAB_MORMOT_SHA" ]]
for repo in "$ROOT" "$MORMOT_DIR"; do
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || { echo "Dirty checkout: $repo" >&2; exit 1; }
done
FPC="${FPC_BIN:-fpc}"
[[ "$("$FPC" -iV)" == 3.2.5 ]]
[[ "$("$FPC" -iTP)-$("$FPC" -iTO)" == x86_64-linux ]]
[[ "$(nproc)" -ge 8 ]] || { echo "Campaign requires at least 8 available logical CPUs" >&2; exit 2; }
for tool in script flock timeout sha256sum xz tar; do command -v "$tool" >/dev/null; done
export LAB_MEMORY_MANAGER=rtl LAB_SQLITE_MODE=dynamic
export LAB_TEST_COLOR=always TERM=xterm-256color SHELL=/bin/bash
export LAB_MT01_STRICT=0 LAB_MT02_EXPECT='' LAB_EP01_EXPECT=official
unset NO_COLOR HEAPTRC
E="$ROOT/build/evidence"
mkdir -p "$E/lab54"
exec 9>"$E/.lab54.lock"
flock -n 9 || { echo "Lab54 collector already active" >&2; exit 1; }
OUT="$(mktemp -d "$E/lab54/$(date -u +%Y%m%dT%H%M%SZ)-mt01-XXXXXXXX")"
printf 'INCOMPLETE\n' > "$OUT/status.txt"
on_exit() {
  local rc=$? archive
  trap - EXIT
  if (( rc != 0 )); then
    set +e
    printf 'FAIL exit=%s\n' "$rc" > "$OUT/status.txt"
    archive="$HOME/LAB54-MT-$(date -u +%Y%m%dT%H%M%SZ)-failure.tar.xz"
    if tar -C "$OUT" -cJf "$archive" . && xz -t "$archive"; then
      (cd "$HOME"; sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256")
      printf 'FAILURE_ARCHIVE=%s\nCHECKSUM=%s.sha256\n' "$archive" "$archive"
    fi
  fi
  echo "EVIDENCE_DIR=$OUT"
  exit "$rc"
}
trap on_exit EXIT
heading() { printf '\033[1;36m%s\033[0m\n' "$*"; }
ok() { printf '\033[1;32m%s\033[0m\n' "$*"; }
printf 'labs_sha=%s\nmormot_sha=%s\nfpc=%s\ntarget=x86_64-linux\nlogical_cpus=%s\n' "$(git -C "$ROOT" rev-parse HEAD)" "$LAB_MORMOT_SHA" "$("$FPC" -iV)" "$(nproc)" > "$OUT/metadata.txt"
lscpu > "$OUT/cpu.txt"
for path in /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver; do
  if [[ -r "$path" ]]; then printf '%s=%s\n' "${path##*/}" "$(cat "$path")" >> "$OUT/metadata.txt"; fi
done
mkdir "$OUT/builds" "$OUT/probes" "$OUT/parallel"
H1=54h1-native-concurrent-assertions
H2=54h2-native-thread-modes
H3=54h3-native-task-scaling
SUITES=(54a-native-test-fixtures 54b-native-filesystem 54b2-bounded-file-read 54c-native-external-process 54c2-process-callbacks 54c3-process-stream-isolation 54c5-process-wait-lifecycle "$H2")
COUNTS=(11 20 22 34 13 40 60 15)
printf 'profile\tlab\telapsed_ms\tsha256\n' > "$OUT/builds.tsv"
build() {
  local profile="$1" lab="$2" dir="$OUT/builds/$1-$2" start end bin
  mkdir "$dir"
  heading "===== BUILD $profile $lab ====="
  start="$(date +%s%N)"
  LAB_BUILD_PROFILE="$profile" bash "$ROOT/scripts/build-labs.sh" "$lab" > "$dir/build.log" 2>&1 || { tail -60 "$dir/build.log"; return 1; }
  end="$(date +%s%N)"
  tail -4 "$dir/build.log"
  if [[ "$profile" == debug ]]; then bin="$ROOT/build/labs/$lab/$lab"; else bin="$ROOT/build/benchmarks/$lab/$lab"; fi
  sha256sum "$bin" > "$dir/binary.sha256"
  printf '%s\t%s\t%s\t%s\n' "$profile" "$lab" "$(((end-start)/1000000))" "$(cut -d ' ' -f1 "$dir/binary.sha256")" >> "$OUT/builds.tsv"
}
for lab in "${SUITES[@]}" "$H1" "$H3"; do build debug "$lab"; done
build benchmark "$H3"

# Each invocation has an owned cwd, a separate PTY, and its own heap/log files.
run_case() (
  set -euo pipefail
  local lab="$1" profile="$2" dir="$3" expected="$4"
  shift 4
  mkdir -p "$dir"
  local bin cmd start end rc=0
  if [[ "$profile" == debug ]]; then
    bin="$ROOT/build/labs/$lab/$lab"
    export HEAPTRC="log=$dir/heaptrc.log"
  else
    bin="$ROOT/build/benchmarks/$lab/$lab"
    unset HEAPTRC
  fi
  cd "$dir"
  sha256sum -c "$OUT/builds/$profile-$lab/binary.sha256" >/dev/null
  printf -v cmd '%q ' timeout 180 "$bin" "$@"
  start="$(date +%s%N)"
  script --quiet --return --flush --command "exec $cmd" /dev/null </dev/null > test.ansi.log 2>&1 || rc=$?
  end="$(date +%s%N)"
  sed -E $'s/\033\\[[0-9;]*m//g;s/\r+$//' test.ansi.log > test.log
  printf '%s\n' "$(((end-start)/1000000))" > elapsed_ms.txt
  (( rc == 0 )) || { cat test.ansi.log; return "$rc"; }
  grep -Fq 'All tests passed successfully.' test.log
  if [[ "$expected" == variable ]]; then
    grep -Eq '^NATIVE_RESULT assertions=[1-9][0-9]* failed=0 cases_failed=0$' test.log
  else
    grep -Fxq "NATIVE_RESULT assertions=$expected failed=0 cases_failed=0" test.log
  fi
  if [[ "$profile" == debug ]]; then
    grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks[[:space:]]*:[[:space:]]*0[[:space:]]*$' heaptrc.log
  fi
  sha256sum -c "$OUT/builds/$profile-$lab/binary.sha256" >/dev/null
  printf 'PASS\n' > status.txt
)
show_probe() {
  local title="$1" dir="$2"
  heading "===== $title ====="
  cat "$dir/test.ansi.log"
  ok "PASS wall_ms=$(cat "$dir/elapsed_ms.txt")"
}
run_case "$H1" debug "$OUT/probes/h1" variable
[[ "$(grep -c '^MT01_RESULT ' "$OUT/probes/h1/test.log")" == 11 ]]
show_probe H1 "$OUT/probes/h1"

for mode in off on; do
  if [[ "$mode" == on ]]; then args=(--multithread); else args=(); fi
  LAB_MT02_EXPECT="$mode" run_case "$H2" debug "$OUT/probes/h2-$mode" 15 "${args[@]}"
  # Run() progress can share a line with the diagnostic marker.
  # Validate the exact set of modes, not the physical line prefix.
  observed_modes="$(grep -oE 'MT02_RESULT mode=[^[:space:]]+' "$OUT/probes/h2-$mode/test.log" | LC_ALL=C sort)"
  expected_modes=
  show_probe "H2 $mode" "$OUT/probes/h2-$mode"
done

run_case "$H3" debug "$OUT/probes/h3-debug" 720
[[ "$(grep -c '^MT03_RESULT ' "$OUT/probes/h3-debug/test.log")" == 18 ]]
show_probe "H3 DEBUG correctness" "$OUT/probes/h3-debug"
# No other campaign workload runs during the optimized CPU measurement.
run_case "$H3" benchmark "$OUT/probes/h3-benchmark" 720
[[ "$(grep -c '^MT03_RESULT ' "$OUT/probes/h3-benchmark/test.log")" == 18 ]]
show_probe "H3 O2 benchmark" "$OUT/probes/h3-benchmark"

# I1: same 8 prebuilt suites, 1/2/4/8 process batches, 3 rounds.
# Fixed batches, not a work-conserving scheduler; no nested --multithread.
printf 'round\tjobs\tsuites\twall_ms\n' > "$OUT/parallel.tsv"
for round in 1 2 3; do
  if (( round % 2 )); then order=(1 2 4 8); else order=(8 4 2 1); fi
  for jobs in "${order[@]}"; do
    dest="$OUT/parallel/r$round-j$jobs"
    mkdir "$dest"
    heading "===== I1 round=$round jobs=$jobs ====="
    start="$(date +%s%N)"
    for ((base=0; base<8; base+=jobs)); do
      pids=()
      for ((i=base; i<base+jobs; i++)); do
        run_case "${SUITES[i]}" debug "$dest/${SUITES[i]}" "${COUNTS[i]}" &
        pids+=("$!")
      done
      bad=0
      for pid in "${pids[@]}"; do wait "$pid" || bad=1; done
      (( bad == 0 )) || { echo "I1 failed: $dest" >&2; exit 1; }
    done
    end="$(date +%s%N)"
    wall=$(((end-start)/1000000))
    printf '%s\t%s\t8\t%s\n' "$round" "$jobs" "$wall" >> "$OUT/parallel.tsv"
    for lab in "${SUITES[@]}"; do
      ok "PASS $lab wall_ms=$(cat "$dest/$lab/elapsed_ms.txt")"
    done
    ok "I1 wall_ms=$wall"
  done
done
[[ "$(wc -l < "$OUT/parallel.tsv")" == 13 ]]
[[ "$(find "$OUT/parallel" -name status.txt -type f | wc -l)" == 96 ]]
printf 'MT_CAMPAIGN_RESULT probes=5 parallel_runs=96 debug_heaptrc_gates=100 optimized_runs=1\n' | tee "$OUT/summary.txt"
printf 'PASS\n' > "$OUT/status.txt"
ARCHIVE="$HOME/LAB54-MT-$(date -u +%Y%m%dT%H%M%SZ)-analysis.tar.xz"
tar -C "$OUT" --exclude='*/build.log' --exclude='*/test.ansi.log' -cJf "$ARCHIVE" .
xz -t "$ARCHIVE"
(cd "$HOME"; sha256sum "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")
printf 'ANALYSIS_ARCHIVE=%s\nCHECKSUM=%s.sha256\n' "$ARCHIVE" "$ARCHIVE"
MT02_RESULT mode=default\nMT02_RESULT mode=forced\nMT02_RESULT mode=inline'
  [[ "$observed_modes" == "$expected_modes" ]] || {
    printf 'Unexpected MT02 diagnostic modes (%s):\n%s\n' "$mode" "$observed_modes" >&2
    exit 1
  }
  show_probe "H2 $mode" "$OUT/probes/h2-$mode"
done

run_case "$H3" debug "$OUT/probes/h3-debug" 720
[[ "$(grep -c '^MT03_RESULT ' "$OUT/probes/h3-debug/test.log")" == 18 ]]
show_probe "H3 DEBUG correctness" "$OUT/probes/h3-debug"
# No other campaign workload runs during the optimized CPU measurement.
run_case "$H3" benchmark "$OUT/probes/h3-benchmark" 720
[[ "$(grep -c '^MT03_RESULT ' "$OUT/probes/h3-benchmark/test.log")" == 18 ]]
show_probe "H3 O2 benchmark" "$OUT/probes/h3-benchmark"

# I1: same 8 prebuilt suites, 1/2/4/8 process batches, 3 rounds.
# Fixed batches, not a work-conserving scheduler; no nested --multithread.
printf 'round\tjobs\tsuites\twall_ms\n' > "$OUT/parallel.tsv"
for round in 1 2 3; do
  if (( round % 2 )); then order=(1 2 4 8); else order=(8 4 2 1); fi
  for jobs in "${order[@]}"; do
    dest="$OUT/parallel/r$round-j$jobs"
    mkdir "$dest"
    heading "===== I1 round=$round jobs=$jobs ====="
    start="$(date +%s%N)"
    for ((base=0; base<8; base+=jobs)); do
      pids=()
      for ((i=base; i<base+jobs; i++)); do
        run_case "${SUITES[i]}" debug "$dest/${SUITES[i]}" "${COUNTS[i]}" &
        pids+=("$!")
      done
      bad=0
      for pid in "${pids[@]}"; do wait "$pid" || bad=1; done
      (( bad == 0 )) || { echo "I1 failed: $dest" >&2; exit 1; }
    done
    end="$(date +%s%N)"
    wall=$(((end-start)/1000000))
    printf '%s\t%s\t8\t%s\n' "$round" "$jobs" "$wall" >> "$OUT/parallel.tsv"
    for lab in "${SUITES[@]}"; do
      ok "PASS $lab wall_ms=$(cat "$dest/$lab/elapsed_ms.txt")"
    done
    ok "I1 wall_ms=$wall"
  done
done
[[ "$(wc -l < "$OUT/parallel.tsv")" == 13 ]]
[[ "$(find "$OUT/parallel" -name status.txt -type f | wc -l)" == 96 ]]
printf 'MT_CAMPAIGN_RESULT probes=5 parallel_runs=96 debug_heaptrc_gates=100 optimized_runs=1\n' | tee "$OUT/summary.txt"
printf 'PASS\n' > "$OUT/status.txt"
ARCHIVE="$HOME/LAB54-MT-$(date -u +%Y%m%dT%H%M%SZ)-analysis.tar.xz"
tar -C "$OUT" --exclude='*/build.log' --exclude='*/test.ansi.log' -cJf "$ARCHIVE" .
xz -t "$ARCHIVE"
(cd "$HOME"; sha256sum "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")
printf 'ANALYSIS_ARCHIVE=%s\nCHECKSUM=%s.sha256\n' "$ARCHIVE" "$ARCHIVE"
