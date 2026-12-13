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
case "${LAB_BUILD_PROFILE:-debug}:${LAB_MEMORY_MANAGER:-rtl}:$lab" in
  benchmark:fpcx64mm:13-api-contract-v1)
    out="$ROOT/build/benchmarks/mm/fpcx64mm/$lab"
    cmd+=(-dFPC_X64MM -Xm) ;;
  benchmark:rtl:13-api-contract-v1) cmd+=(-Xm) ;;
  benchmark:rtl:scale-01-vertical) cmd+=(-Xm) ;;
  benchmark:server:scale-01-vertical)
    out="$ROOT/build/benchmarks/mm/server/$lab"
    cmd+=(-dFPC_X64MM -Xm) ;;
  debug:rtl:24-memory-allocators|benchmark:rtl:24-memory-allocators) cmd+=(-Xm) ;;
  benchmark:server:24-memory-allocators|benchmark:boost:24-memory-allocators|benchmark:libc:24-memory-allocators|benchmark:server-leaks:24-memory-allocators)
    manager="$LAB_MEMORY_MANAGER"
    out="$ROOT/build/benchmarks/mm/$manager/$lab"
    cmd+=(-Xm)
    case "$manager" in
      server) cmd+=(-dFPC_X64MM) ;;
      boost) cmd+=(-dFPC_X64MM -dFPCMM_BOOST) ;;
      libc) cmd+=(-dFPC_LIBCMM) ;;
      server-leaks) cmd+=(-dFPC_X64MM -dFPCMM_REPORTMEMORYLEAKS) ;;
    esac ;;
  *:rtl:*) ;;
  *) echo "Unsupported memory manager for this lab and build profile" >&2; exit 2 ;;
esac
if [[ "$lab" == 44-mvc-app-headless ]]; then
  # Rebuild the isolated lab without stale compiled units.
  rm -rf -- "$out/units"
fi
case "${LAB_SQLITE_MODE:-dynamic}" in
  dynamic) cmd+=(-dNOSQLITE3STATIC) ;;
  static) ;;
  *) echo "Invalid LAB_SQLITE_MODE" >&2; exit 2 ;;
esac
echo "SQLite mode=${LAB_SQLITE_MODE:-dynamic}"
mkdir -p "$out/units"
for dir in "" /core /net; do cmd+=("-Fi$MORMOT_DIR/src$dir"); done
for dir in app core crypt db lib net orm rest soa script misc; do cmd+=("-Fu$MORMOT_DIR/src/$dir"); done
if [[ "$lab" == 44-mvc-app-headless ]]; then
  cmd+=("-Fu$ROOT/labs/mvc-control-room")
fi
cmd+=("-Fu$ROOT/labs/$lab" "-Fu$ROOT/labs/support" "-Fl$MORMOT_DIR/static/x86_64-linux" "-FU$out/units" "-FE$out" "-o$out/$lab" "$ROOT/labs/$lab/main.pas")
printf 'Compiler command:'
printf ' %q' "${cmd[@]}"
printf '\n'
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
