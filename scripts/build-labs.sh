#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FPC="${FPC_BIN:-fpc}"
: "${MORMOT_DIR:?Set MORMOT_DIR to the official mORMot2 checkout}"
MORMOT_REVISION="$(git -C "$MORMOT_DIR" rev-parse HEAD)"
if [[ -n "${LAB_MORMOT_SHA:-}" ]]; then
  [[ "$MORMOT_REVISION" == "$LAB_MORMOT_SHA" ]] || {
    echo "mORMot2 revision mismatch" >&2
    exit 1
  }
fi
echo "mORMot2 revision=$MORMOT_REVISION"
[[ "$("$FPC" -iV)" == 3.2.5 ]] || { echo "Expected FPC 3.2.5" >&2; exit 1; }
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
case "${LAB_SQLITE_MODE:-dynamic}" in
  dynamic) cmd+=(-dNOSQLITE3STATIC) ;;
  static) ;;
  *) echo "Invalid LAB_SQLITE_MODE" >&2; exit 2 ;;
esac
case "${LAB_RESTMEMORY_C1:-0}" in
  0) ;;
  1) [[ "$lab" == 53e-restmemory-tracking ]] || { echo "C1 API probe requires Lab 53E" >&2; exit 2; }
     cmd+=(-dLAB_RESTMEMORY_C1) ;;
  *) echo "Invalid LAB_RESTMEMORY_C1" >&2; exit 2 ;;
esac
case "${LAB_RESTMEMORY_C5:-0}" in
  0) ;;
  1) [[ "$lab" == 53e-restmemory-tracking ]] || { echo "C5 requires Lab 53E" >&2; exit 2; }
     cmd+=(-dLAB_RESTMEMORY_C5) ;;
  *) echo "Invalid LAB_RESTMEMORY_C5" >&2; exit 2 ;;
esac
case "${LAB_RESTMEMORY_C503:-0}" in
  0) ;;
  1|faults)
    [[ "${LAB_RESTMEMORY_C1:-0}" == 1 && "${LAB_RESTMEMORY_C5:-0}" == 1 ]] || exit 2
    cmd+=(-dLAB_RESTMEMORY_C503)
    if [[ $LAB_RESTMEMORY_C503 == faults ]]; then
      [[ "${LAB_BUILD_PROFILE:-debug}" == debug ]] || exit 2
      cmd+=(-dRESTMEMORY_FAULTS)
    fi ;;
  *) echo "Invalid LAB_RESTMEMORY_C503" >&2; exit 2 ;;
esac
case "${LAB_RESTMEMORY_UPDI_FAULTS:-0}" in
  0) ;;
  1) [[ "$lab" == 53e-restmemory-tracking && "${LAB_BUILD_PROFILE:-debug}" == debug &&
       "${LAB_RESTMEMORY_C5:-0}" == 1 && "${LAB_RESTMEMORY_C1:-0}" == 0 ]] || exit 2
     cmd+=(-dRESTMEMORY_UPDI_FAULTS) ;;
  *) exit 2 ;;
esac
case "${LAB_RESTMEMORY_PROFILE:-0}" in
  0) ;;
  1) [[ "$lab" == 53e-restmemory-tracking ]] || { echo "Profile requires Lab 53E" >&2; exit 2; }
     cmd+=(-dRESTMEMORY_PROFILE) ;;
  *) echo "Invalid LAB_RESTMEMORY_PROFILE" >&2; exit 2 ;;
esac
echo "SQLite mode=${LAB_SQLITE_MODE:-dynamic}"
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
