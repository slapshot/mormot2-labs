#!/usr/bin/env bash
# EP01-A6C healthy-path paired benchmark. No fault injection or HeapTrc.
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
  [[ -z "$(git -C "$repo" status --porcelain)" ]] || { echo "Dirty checkout: $repo" >&2; exit 1; }
done
FPC="${FPC_BIN:-fpc}"
[[ "$("$FPC" -iV)" == 3.2.5 ]]
[[ "$("$FPC" -iTP)-$("$FPC" -iTO)" == x86_64-linux ]]
export LAB_BUILD_PROFILE=benchmark LAB_MEMORY_MANAGER=rtl LAB_SQLITE_MODE=dynamic
unset HEAPTRC
E="$ROOT/build/evidence"
mkdir -p "$E/lab54"
exec 9>"$E/.lab54.lock"
flock -n 9 || { echo "Lab 54 collector already active" >&2; exit 1; }
OUT="$(mktemp -d "$E/lab54/$(date -u +%Y%m%dT%H%M%SZ)-ep01-a6c-XXXXXXXX")"
printf 'INCOMPLETE\n' > "$OUT/status.txt"
trap 'rc=$?; if (( rc != 0 )); then printf "FAIL exit=%s\n" "$rc" > "$OUT/status.txt"; fi; echo "EVIDENCE_DIR=$OUT"' EXIT
heading() { printf '\033[1;36m%s\033[0m\n' "$*"; }
printf 'labs_sha=%s\nofficial_sha=%s\ncandidate_sha=%s\nfpc=%s\ntarget=x86_64-linux\nprofile=benchmark-O2\nmemory_manager=rtl\nsqlite=dynamic\nrounds=10\nsmall_per_round=10\nlarge_per_round=2\n' "$(git -C "$ROOT" rev-parse HEAD)" "$BASE" "$PATCH" "$("$FPC" -iV)" > "$OUT/metadata.txt"
uname -srmo >> "$OUT/metadata.txt"
lscpu > "$OUT/cpu.txt"
for path in /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver; do
  if [[ -r "$path" ]]; then printf '%s=%s\n' "${path##*/}" "$(cat "$path")" >> "$OUT/metadata.txt"; fi
done
LAB=54c6-process-healthy-benchmark
for mode in official candidate; do
  if [[ "$mode" == official ]]; then UP="$A"; SHA="$BASE"; else UP="$B"; SHA="$PATCH"; fi
  mkdir "$OUT/$mode"
  heading "===== BUILD $mode ====="
  MORMOT_DIR="$UP" LAB_MORMOT_SHA="$SHA" bash "$ROOT/scripts/build-labs.sh" "$LAB" > "$OUT/$mode/build.log" 2>&1 || { tail -60 "$OUT/$mode/build.log"; exit 1; }
  tail -4 "$OUT/$mode/build.log"
  cp "$ROOT/build/benchmarks/$LAB/$LAB" "$OUT/$mode/benchmark"
  (cd "$OUT/$mode"; sha256sum benchmark > binary.sha256; sha256sum -c binary.sha256)
done
printf 'round\tposition\tmode\tworkload\titeration\tmicroseconds\tbytes\tcallbacks\n' > "$OUT/samples.tsv"
for mode in official candidate; do
  heading "===== WARMUP $mode ====="
  for work in small large; do
    (cd "$OUT/$mode"; timeout 90 ./benchmark "$work" 2) | tee "$OUT/$mode/warmup-$work.log"
  done
done
for ((round=1;round<=10;round++)); do
  if (( round % 2 )); then order=(official candidate); else order=(candidate official); fi
  for work in small large; do
    if [[ "$work" == small ]]; then n=10; bytes=10; else n=2; bytes=16777216; fi
    pos=0
    for mode in "${order[@]}"; do
      pos=$((pos+1))
      heading "===== ROUND $round $work $mode ====="
      log="$OUT/$mode/round-$round-$work.log"
      (cd "$OUT/$mode"; sha256sum -c binary.sha256 >/dev/null; timeout 180 ./benchmark "$work" "$n") | tee "$log"
      awk -v r="$round" -v p="$pos" -v m="$mode" -v w="$work" -v n="$n" -v b="$bytes" '
        BEGIN {OFS="\t"}
        $1=="EP01_BENCH" {
          k++;
          if (NF!=6 || $2!=w || $3!=k || $4 !~ /^[0-9]+$/ || $4<=0 || $5!=b || $6 !~ /^[0-9]+$/ || $6<=0) exit 1;
          print r,p,m,w,$3,$4,$5,$6
        }
        END {if(k!=n) exit 1}
      ' "$log" >> "$OUT/samples.tsv"
    done
  done
done
for mode in official candidate; do (cd "$OUT/$mode"; sha256sum -c binary.sha256); done
[[ "$(wc -l < "$OUT/samples.tsv")" == 241 ]]
printf 'PASS\n' > "$OUT/status.txt"
printf 'EP01_A6C_RESULT samples=240 rounds=10 validation=PASS\n' | tee "$OUT/summary.txt"
ARCHIVE="$HOME/EP01-A6C-$(date -u +%Y%m%dT%H%M%SZ)-analysis.tar.xz"
# Archive all evidence, except executable copies and verbose build logs.
tar -C "$OUT" --exclude='./official/benchmark' --exclude='./candidate/benchmark' --exclude='*/build.log' -cJf "$ARCHIVE" .
xz -t "$ARCHIVE"
(cd "$HOME"; sha256sum "$(basename "$ARCHIVE")" > "$(basename "$ARCHIVE").sha256")
printf 'ANALYSIS_ARCHIVE=%s\nCHECKSUM=%s.sha256\n' "$ARCHIVE" "$ARCHIVE"
