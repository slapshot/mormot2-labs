#!/usr/bin/env bash
# SCALE-02B1-R1 only. Preserve build/test failure evidence; no benchmark or network.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
mkdir -p "$ROOT/build/evidence"
EV="$(mktemp -d "$ROOT/build/evidence/SCALE-02B1-R1-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX")"
touch "$EV/start.marker"
export LAB_MORMOT_SHA="${LAB_MORMOT_SHA:-18b2c4628cd520324a22d1b39a57f7cdd1c9d0ff}"
export LAB_SQLITE_MODE=dynamic
set +e
(
  set -Eeuo pipefail
  echo '===== SCALE-02B1-R1 PREFLIGHT ====='
  git status --short --branch
  git rev-parse HEAD
  [[ -z "$(git status --porcelain)" ]] || { echo 'Working tree not clean'; exit 2; }
  : "${MORMOT_DIR:?Set MORMOT_DIR}"
  git -C "$MORMOT_DIR" rev-parse HEAD
  [[ -z "$(git -C "$MORMOT_DIR" status --porcelain)" ]] || { echo 'Upstream working tree not clean'; exit 2; }
  echo "Expected upstream revision: $LAB_MORMOT_SHA"
  if [[ -n "${LAB_STATIC_ASSET_SOURCE:-}" ]]; then
    echo "Static support assets reused from: $LAB_STATIC_ASSET_SOURCE"
  fi
  "${FPC_BIN:-fpc}" -iV
  bash scripts/test-native.sh scale-02-paging-repro
) 2>&1 | tee "$EV/gate.log"
statuses=("${PIPESTATUS[@]}")
set -e
rc="${statuses[0]}"
if (( statuses[1] != 0 )); then rc=1; fi
runs=()
RUNDIR="$ROOT/build/labs/scale-02-paging-repro/runs"
if [[ -d "$RUNDIR" ]]; then
  mapfile -d '' -t runs < <(find "$RUNDIR" -mindepth 1 -maxdepth 1 -type d -newer "$EV/start.marker" -print0)
fi
if (( ${#runs[@]} == 1 )); then
  cp -a -- "${runs[0]}" "$EV/native-run"
fi
complete=no
if [[ -s "$EV/native-run/test.log" && -s "$EV/native-run/heaptrc.log" ]] &&
   grep -Eq 'SQLITE_VERSION[[:space:]]+3\.54\.1([[:space:]]|$)' "$EV/native-run/test.log" &&
   grep -Eq 'SQLITE_SOURCE_ID[[:space:]]+[^[:space:]]+' "$EV/native-run/test.log"; then
  complete=yes
fi
if (( rc == 0 )) && [[ "$complete" != yes ]]; then
  echo 'FAIL: missing native evidence or SQLite baseline mismatch' | tee -a "$EV/gate.log"
  rc=1
fi
printf 'exit_status=%s\nnative_run_count=%s\nnative_evidence_complete=%s\n' \
  "$rc" "${#runs[@]}" "$complete" > "$EV/result.txt"
tar -cJf "$EV.tar.xz" -C "$(dirname "$EV")" "$(basename "$EV")"
sha256sum "$EV.tar.xz" > "$EV.tar.xz.sha256"
printf 'Evidence archive: %s\nEvidence checksum: %s\n' "$EV.tar.xz" "$EV.tar.xz.sha256"
exit "$rc"
