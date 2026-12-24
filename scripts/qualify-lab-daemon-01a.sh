#!/usr/bin/env bash
# LAB-DAEMON-01A qualification gate: Lab 28 (existing) + Lab 28B (new).
# Native suites with HeapTrc gates, benchmark build for C10 measurements,
# black-box harnesses for signals/drain/fork/wait-modes, residual check.
# Raw logs stay under build/ (private); do not publish them.
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
: "${MORMOT_DIR:?Set MORMOT_DIR to the official mORMot2 checkout}"
echo "== toolchain"
echo "mORMot2 revision: $(git -C "$MORMOT_DIR" rev-parse HEAD)"
git -C "$MORMOT_DIR" diff --quiet HEAD -- src && echo "mORMot2 tree: clean"
echo "FPC: $("${FPC_BIN:-fpc}" -iV)  host: $(uname -srm)"
echo "Labs HEAD: $(git -C "$ROOT" rev-parse HEAD) branch $(git -C "$ROOT" branch --show-current)"
echo "== native suites (debug + HeapTrc)"
bash "$ROOT/scripts/test-native.sh" 28-linux-lifecycle 28b-syndaemon-lifecycle
echo "== benchmark profile (C10 measurements)"
LAB_BUILD_PROFILE=benchmark bash "$ROOT/scripts/build-labs.sh" 28b-syndaemon-lifecycle >/dev/null
sha256sum "$ROOT/build/labs/28b-syndaemon-lifecycle/28b-syndaemon-lifecycle" \
          "$ROOT/build/benchmarks/28b-syndaemon-lifecycle/28b-syndaemon-lifecycle"
echo "== black-box harnesses"
cd "$ROOT/labs/tests"
python3 -m unittest test_lab28_lifecycle -v
python3 -m unittest test_lab28b_syndaemon -v
echo "== residual process check"
if pgrep -f 'build/(labs|benchmarks)/(28-linux-lifecycle|28b-syndaemon-lifecycle)' >/dev/null 2>&1; then
  echo "FAIL: residual lab processes" >&2
  pgrep -fa '28-linux-lifecycle|28b-syndaemon-lifecycle' >&2 || true
  exit 1
fi
echo "PASS: LAB-DAEMON-01A qualification (Lab 28 + Lab 28B)"
