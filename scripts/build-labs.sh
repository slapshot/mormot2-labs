#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FPC="${FPC_BIN:-fpc}"
: "${MORMOT_DIR:?Set MORMOT_DIR to the pinned mORMot2 checkout}"
PIN=ead6470c0c4abba78c11ca8bc157e5cfee804972
[[ "$("$FPC" -iV)" == 3.2.5 ]] || { echo "Expected FPC 3.2.5" >&2; exit 1; }
[[ "$(git -C "$MORMOT_DIR" rev-parse HEAD)" == "$PIN" ]] || { echo "mORMot2 pin mismatch" >&2; exit 1; }
git -C "$MORMOT_DIR" diff --quiet HEAD -- src || { echo "Modified upstream sources" >&2; exit 1; }
[[ $# == 1 && "$1" =~ ^[a-z0-9]+(-[a-z0-9]+)+$ && -f "$ROOT/labs/$1/main.pas" ]] || { echo "Usage: $0 lab-directory" >&2; exit 2; }
lab="$1"
case "${LAB_BUILD_PROFILE:-debug}" in
  debug)
    out="$ROOT/build/labs/$lab"
    cmd=("$FPC" -B -MDelphi -O1 -g -gl -gh -Tlinux -Px86_64 -Se10) ;;
  benchmark)
    out="$ROOT/build/benchmarks/$lab"
    cmd=("$FPC" -B -MDelphi -O2 -Tlinux -Px86_64 -Se10) ;;
  *) echo "Unsupported build profile" >&2; exit 2 ;;
esac
[[ "${LAB_MEMORY_MANAGER:-rtl}" == rtl ]] || { echo "Only RTL allocator is supported by this runner" >&2; exit 2; }
if [[ "$lab" == 44-mvc-app-headless ]]; then
  # Rebuild the isolated lab without stale compiled units.
  rm -rf -- "$out/units"
fi
mkdir -p "$out/units"
for dir in "" /core /net; do cmd+=("-Fi$MORMOT_DIR/src$dir"); done
for dir in app core crypt db lib net orm rest soa script misc; do cmd+=("-Fu$MORMOT_DIR/src/$dir"); done
if [[ "$lab" == 44-mvc-app-headless ]]; then
  cmd+=("-Fu$ROOT/labs/mvc-control-room")
fi
cmd+=("-Fu$ROOT/labs/$lab" "-Fu$ROOT/labs/support" "-Fl$MORMOT_DIR/static/x86_64-linux" "-FU$out/units" "-FE$out" "-o$out/$lab" "$ROOT/labs/$lab/main.pas")
"${cmd[@]}"

if [[ "$lab" == 44-mvc-app-headless ]]; then
  forbidden="$(find "$out/units" -maxdepth 1 -type f \
    \( -iname "lab.control.mvc.ppu" -o -iname "lab.control.actions.ppu" \
       -o -iname "mormot.core.mvc.ppu" -o -iname "mormot.rest.*.ppu" \
       -o -iname "mormot.orm.*.ppu" -o -iname "mormot.db.*.ppu" \) -print)"
  if [[ -n "$forbidden" ]]; then
    printf "Forbidden compiled dependency in headless lab:\n%s\n" "$forbidden" >&2
    exit 1
  fi
fi
