#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_BUILD_PROFILE=debug LAB_MEMORY_MANAGER=rtl
count=0
for main in "$ROOT"/labs/*/main.pas; do
  lab="$(basename "$(dirname "$main")")"
  printf '\n=== BUILD %s ===\n' "$lab"
  bash "$ROOT/scripts/build-labs.sh" "$lab"
  count=$((count+1))
done
printf 'PASS: compiled %d programs\n' "$count"
