#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FPC="$(command -v "${FPC_BIN:-fpc}")"
LAZBUILD="${LAZBUILD_BIN:-lazbuild}"
: "${MORMOT_DIR:?Set MORMOT_DIR to the official mORMot2 checkout}"
MORMOT_DIR="$(cd "$MORMOT_DIR" && pwd)"
[[ "$("$FPC" -iV)" == 3.2.5 ]] || { echo "Expected FPC 3.2.5" >&2; exit 1; }
MORMOT_REVISION="$(git -C "$MORMOT_DIR" rev-parse HEAD)"
if [[ -n "${LAB_MORMOT_SHA:-}" ]]; then
  [[ "$MORMOT_REVISION" == "$LAB_MORMOT_SHA" ]] || {
    echo "mORMot2 revision mismatch" >&2
    exit 1
  }
fi
echo "mORMot2 revision=$MORMOT_REVISION"
git -C "$MORMOT_DIR" diff --quiet HEAD -- src || { echo "Modified upstream sources" >&2; exit 1; }
WS="${LCL_WIDGETSET:-qt6}"
[[ "$WS" =~ ^[a-zA-Z0-9]+$ ]] || exit 2
[[ $# == 0 ]] || { echo "Usage: $0" >&2; exit 2; }
lazargs=(--compiler="$FPC" --widgetset="$WS")
if [[ -n "${LAZARUS_DIR:-}" ]]; then
  [[ -f "$LAZARUS_DIR/lcl/lcltype.pp" ]] || { echo "Missing LCL sources" >&2; exit 1; }
  lazargs+=(--lazarusdir="$LAZARUS_DIR")
fi
if [[ -n "${LAZARUS_PCP:-}" ]]; then
  mkdir -p "$LAZARUS_PCP"
  lazargs+=(--pcp="$LAZARUS_PCP")
fi
case "${LCL_REBUILD:-0}" in
  0) ;;
  1) lazargs+=(--build-all --recursive) ;;
  *) echo "LCL_REBUILD must be 0 or 1" >&2; exit 2 ;;
esac
# Generate local IDE projects from absolute paths, without committing workstation paths.
python3 - "$ROOT" "$MORMOT_DIR" <<'PY'
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
root, mormot = map(Path, sys.argv[1:])
src = root / "labs/44-mvc-app-headless/desktop"
shared = root / "labs/mvc-control-room"
for name in ("desktop-local", "desktop-remote"):
    out = root / "build/desktop" / name
    out.mkdir(parents=True, exist_ok=True)
    (out / "units").mkdir(exist_ok=True)
    config = ET.Element("CONFIG")
    project = ET.SubElement(config, "ProjectOptions")
    ET.SubElement(project, "Version", Value="12")
    general = ET.SubElement(project, "General")
    flags = ET.SubElement(general, "Flags")
    ET.SubElement(flags, "MainUnitHasCreateFormStatements", Value="True")
    ET.SubElement(general, "MainUnit", Value="0")
    ET.SubElement(general, "Title", Value=name)
    packages = ET.SubElement(project, "RequiredPackages", Count="1")
    ET.SubElement(ET.SubElement(packages, "Item1"), "PackageName", Value="LCL")
    units = ET.SubElement(project, "Units", Count="1")
    unit = ET.SubElement(units, "Unit0")
    ET.SubElement(unit, "Filename", Value=str(src / (name + ".lpr")))
    ET.SubElement(unit, "IsPartOfProject", Value="True")
    options = ET.SubElement(config, "CompilerOptions")
    ET.SubElement(options, "Version", Value="11")
    target = ET.SubElement(options, "Target")
    ET.SubElement(target, "Filename", Value=str(out / name))
    search = ET.SubElement(options, "SearchPaths")
    dirs = ["app", "core", "crypt", "db", "lib", "net", "orm", "rest", "soa", "script", "misc"]
    ET.SubElement(search, "OtherUnitFiles", Value=";".join(map(str, [src, shared] + [mormot / "src" / d for d in dirs])))
    ET.SubElement(search, "IncludeFiles", Value=";".join(map(str, [mormot / "src", mormot / "src/core", mormot / "src/net"])))
    ET.SubElement(search, "Libraries", Value=str(mormot / "static/x86_64-linux"))
    ET.SubElement(search, "UnitOutputDirectory", Value=str(out / "units"))
    other = ET.SubElement(options, "Other")
    ET.SubElement(other, "CustomOptions", Value="-MDelphi -g -gl -gh")
    ET.ElementTree(config).write(out / (name + ".lpi"), encoding="UTF-8", xml_declaration=True)
PY
for name in desktop-local desktop-remote; do
  out="$ROOT/build/desktop/$name"
  rm -rf -- "$out/units"
  mkdir -p "$out/units"
  "$LAZBUILD" "${lazargs[@]}" "$out/$name.lpi"
  # Inspect newly compiled units: this is a targeted build guard, not a full
  # dependency graph. No server, ORM, or concrete core in the remote executable.
  forbidden="$(find "$out/units" -maxdepth 1 -type f \( -iname 'lab.control.mvc.ppu' -o -iname 'lab.control.actions.ppu' -o -iname 'mormot.core.mvc.ppu' -o -iname 'mormot.rest.*.ppu' -o -iname 'mormot.orm.*.ppu' -o -iname 'mormot.db.*.ppu' \) -print)"
  if [[ "$name" == desktop-remote ]]; then
    forbidden+="$(find "$out/units" -maxdepth 1 -type f \( -iname 'lab.control.domain.ppu' -o -iname 'lab.control.application.ppu' \) -print)"
  else
    forbidden+="$(find "$out/units" -maxdepth 1 -type f -iname 'lab.desktop.http.ppu' -print)"
  fi
  [[ -z "$forbidden" ]] || { printf 'Forbidden compiled dependencies:\n%s\n' "$forbidden" >&2; exit 1; }
  [[ -x "$out/$name" ]] || { echo "Missing desktop executable" >&2; exit 1; }
  printf "BUILD AND DEPENDENCY GUARD PASS: %s\n" "$name"
done
