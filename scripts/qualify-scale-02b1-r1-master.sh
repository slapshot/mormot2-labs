#!/usr/bin/env bash
# Build an isolated exact master worktree and reuse only the local mORMot static support bundle.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE_INPUT="${MORMOT_DIR:?Set MORMOT_DIR to the existing official mORMot2 checkout}"
BASE="$(git -C "$BASE_INPUT" rev-parse --show-toplevel)"
MASTER_SHA="4bc526001646f85c160c9e8155aea9e93ffce6e5"
ASSET_DIR="$BASE/static/x86_64-linux"
for asset in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
  [[ -s "$ASSET_DIR/$asset" ]] || {
    echo "STOP: required local support asset missing: $ASSET_DIR/$asset" >&2
    exit 2
  }
done
git -C "$BASE" cat-file -e "${MASTER_SHA}^{commit}" || {
  echo "STOP: master commit is not present locally; fetch upstream master first" >&2
  exit 2
}
TMP="$(mktemp -d "${TMPDIR:-/tmp}/scale-02b1-r1-master.XXXXXXXX")"
WORKTREE="$TMP/mormot2-master"
cleanup() {
  if [[ -d "$WORKTREE" ]]; then
    git -C "$BASE" worktree remove --force "$WORKTREE" >/dev/null 2>&1 || true
  fi
  rm -rf -- "$TMP"
}
trap cleanup EXIT
git -C "$BASE" worktree add --detach "$WORKTREE" "$MASTER_SHA"
# The upstream static support bundle is intentionally ignored by Git.
# Link it into the isolated worktree; do not copy or modify upstream sources.
mkdir -p "$WORKTREE/static/x86_64-linux"
for asset in "$ASSET_DIR"/*; do
  [[ -e "$asset" ]] || continue
  ln -s "$asset" "$WORKTREE/static/x86_64-linux/$(basename "$asset")"
done
for asset in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
  [[ -s "$WORKTREE/static/x86_64-linux/$asset" ]] || {
    echo "STOP: failed to expose support asset $asset" >&2
    exit 2
  }
done
[[ -z "$(git -C "$WORKTREE" status --porcelain)" ]] || {
  echo "STOP: isolated upstream worktree is not clean" >&2
  git -C "$WORKTREE" status --short
  exit 2
}
echo "===== SCALE-02B1-R1 MASTER QUALIFICATION ====="
echo "upstream_commit=$MASTER_SHA"
echo "static_support_source=$ASSET_DIR"
rc=0
MORMOT_DIR="$WORKTREE" \
LAB_MORMOT_SHA="$MASTER_SHA" \
LAB_STATIC_ASSET_SOURCE="$ASSET_DIR" \
FPC_BIN="${FPC_BIN:-fpc}" \
  bash "$ROOT/scripts/qualify-scale-02b1-r1.sh" || rc=$?
echo "MASTER_NATIVE_EXIT=$rc"
exit "$rc"
