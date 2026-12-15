#!/usr/bin/env bash
# C4-01C: official mORMot2 headless regression on official, C3 and C4.
# Builds are isolated and sequential. Raw logs/evidence remain local.
set -Eeuo pipefail

ROOT="$HOME/MyProjects/Dev-Projects"
EVID="$ROOT/labs/mormot2-labs/build/evidence"
WTROOT="$ROOT/worktrees"
OFFICIAL=80bfb37efa3dadca3d91ba789af220b55e46dc87
C3=e2b75fd6530e1cbe865f0d740ac51875595d7bd0
C4=724ad6d540561ebf7f5136f9fc1cbd7041fd6a07
UNIT=src/orm/mormot.orm.storage.pas
LABS_BRANCH=research/restmemory-c4
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"

mkdir -p "$EVID" "$WTROOT"
RUN="$(mktemp -d "$EVID/RESTMEMORY-C4-01C-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
W=
RT=
TEE_PID=

finish() {
  local rc=$?
  trap - EXIT
  set +e
  if [[ -n "$TEE_PID" ]]; then
    exec 1>&3 2>&4 3>&- 4>&-
    wait "$TEE_PID" || rc=1
  fi
  printf '%s\n' "$rc" > "$RUN/gate-exit.txt"
  if tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
     sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    printf '\nLOCAL EVIDENCE: %s\nCHECKSUM: %s\nEXIT=%s\n' \
      "$RUN.tar.xz" "$RUN.tar.xz.sha256" "$rc"
  else
    rc=1
    echo 'ERROR: local evidence packaging failed' >&2
  fi
  [[ -z "$RT" ]] || rm -rf -- "$RT"
  [[ -z "$W" ]] || rm -rf -- "$W"
  exit "$rc"
}
trap finish EXIT

exec 3>&1 4>&2
exec > >(tee "$RUN/gate.log" >&3) 2>&1
TEE_PID=$!
exec 9>"$WTROOT/restmemory-c4-01c.lock"
flock -n 9 || { echo 'STOP: another C4-01C gate is active'; exit 1; }

export GIT_PAGER=cat PAGER=cat LC_ALL=C
FPC_BIN="$(command -v "${FPC_BIN:-fpc}")" || {
  echo 'STOP: FPC launcher not found'; exit 1;
}
check_hash() {
  printf '%s  %s\n' "$1" "$2" | sha256sum -c -
}
stop() {
  echo "STOP: $*" >&2
  exit 1
}

echo '===== C4-01C PREFLIGHT ====='
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || stop 'Expected FPC 3.2.5'
check_hash 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b "$FPC_BIN"
PPC="$("$FPC_BIN" -PB)"
PPC="$(command -v "$PPC")" || stop 'Cannot resolve ppcx64 reported by FPC -PB'
check_hash cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13 "$PPC"

SQLITE_LIB="$(python3 -I - "$SQLID" <<'PY'
import ctypes as C
import sys
from pathlib import Path
class Info(C.Structure):
    _fields_ = [('name', C.c_char_p), ('base', C.c_void_p),
                ('symbol', C.c_char_p), ('address', C.c_void_p)]
lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_sourceid.restype = C.c_char_p
assert lib.sqlite3_sourceid().decode() == sys.argv[1], 'SQLite source ID mismatch'
fn = C.CDLL(None).dladdr
fn.argtypes = [C.c_void_p, C.POINTER(Info)]
fn.restype = C.c_int
info = Info()
assert fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(info)) and info.name
print(Path(info.name.decode()).resolve(strict=True))
PY
)"
check_hash 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a "$SQLITE_LIB"

OPENSSL_VERSION="$(openssl version 2>&1)" || stop 'OpenSSL command unavailable'
[[ "$OPENSSL_VERSION" == OpenSSL\ 4.1.1* ]] || stop "Expected OpenSSL 4.1.1, got: $OPENSSL_VERSION"

[[ -d "$STATIC" ]] || stop "Missing static directory $STATIC"
for pair in \
  '4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592 sha512-x64sse4.o' \
  '62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3 crc32c64.o' \
  '195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5 libdeflatepas.a'; do
  read -r hash file <<< "$pair"
  [[ -s "$STATIC/$file" ]] || stop "Missing static object $STATIC/$file"
  check_hash "$hash" "$STATIC/$file"
done

command -v timeout >/dev/null || stop 'timeout command missing'
command -v flock >/dev/null || stop 'flock command missing'
command -v git >/dev/null || stop 'git command missing'
command -v python3 >/dev/null || stop 'python3 command missing'
if pgrep -x ppcx64 >/dev/null || pgrep -x lazbuild >/dev/null; then
  stop 'Active compiler detected; run this gate without other builds'
fi
if [[ "${1:-}" == --preflight-only ]]; then
  echo '===== C4-01C LOCAL DEPENDENCY PREFLIGHT PASS ====='
  exit 0
fi
(( $# == 0 )) || stop 'Usage: runner [--preflight-only]'

W="$(mktemp -d "$WTROOT/restmemory-c4-01c-XXXXXXXX")"
RT="$(mktemp -d /tmp/m2c4c-XXXXXXXX)"
{
  date -Is
  hostname
  uname -a
  lscpu
  printf 'OFFICIAL=%s\nC3=%s\nC4=%s\nSTATIC=%s\nRUNTIME=%s\n' \
    "$OFFICIAL" "$C3" "$C4" "$STATIC" "$RT"
  printf 'FPC=%s\nPPC=%s\nSQLITE=%s\nOPENSSL=%s\n' \
    "$FPC_BIN" "$PPC" "$SQLITE_LIB" "$OPENSSL_VERSION"
  sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB" \
    "$STATIC/sha512-x64sse4.o" "$STATIC/crc32c64.o" "$STATIC/libdeflatepas.a"
  openssl version -a
  ldconfig -p | grep -E 'lib(crypto|ssl)\.so' || true
} > "$RUN/provenance.log"

echo '===== ISOLATED SOURCE CHECKOUT ====='
git clone --bare --single-branch --branch "$LABS_BRANCH" \
  https://github.com/slapshot/mORMot2.git "$W/framework.git"
for sha in "$OFFICIAL" "$C3" "$C4"; do
  git --git-dir="$W/framework.git" cat-file -e "$sha^{commit}" ||
    stop "Missing framework commit $sha"
done
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C3^")" == 83dcba688640c8632d0f9fa082faab9ed1ce5f8e ]]
[[ "$(git --git-dir="$W/framework.git" rev-parse "$C4^")" == "$C3" ]]
[[ "$(git --git-dir="$W/framework.git" diff --name-only "$OFFICIAL" "$C4")" == "$UNIT" ]] ||
  stop 'Official-to-C4 diff is not limited to mormot.orm.storage.pas'
# The upstream Pascal unit is CRLF; tell Git to treat CR as the line terminator,
# while still rejecting other trailing whitespace in added lines.
git --git-dir="$W/framework.git" -c core.whitespace=cr-at-eol diff --check "$OFFICIAL" "$C4"

for variant in official c3 c4; do
  case "$variant" in
    official) sha="$OFFICIAL" ;;
    c3) sha="$C3" ;;
    c4) sha="$C4" ;;
  esac
  git --git-dir="$W/framework.git" worktree add --detach "$W/$variant" "$sha"
  [[ "$(git -C "$W/$variant" rev-parse HEAD)" == "$sha" ]]
  [[ -f "$W/$variant/test/mormot2tests.dpr" ]]
  mkdir -p "$W/$variant/static/x86_64-linux"
  cp -a "$STATIC/." "$W/$variant/static/x86_64-linux/"
  for file in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
    cmp "$STATIC/$file" "$W/$variant/static/x86_64-linux/$file"
  done
  for path in \
    src/tools/ecc/mormot.tools.ecc.pas \
    src/tools/jop/mormot.tools.jop.pas; do
    [[ -s "$W/$variant/$path" ]] || stop "Missing test-project unit $path in $variant"
  done
  sha256sum "$W/$variant/$UNIT" >> "$RUN/provenance.log"
  sha256sum "$W/$variant/test/mormot2tests.dpr" \
    "$W/$variant/test/test.orm.sqlite3.pas" \
    "$W/$variant/test/test.orm.threads.pas" \
    "$W/$variant/src/tools/ecc/mormot.tools.ecc.pas" \
    "$W/$variant/src/tools/jop/mormot.tools.jop.pas" >> "$RUN/provenance.log"
  git -C "$W/$variant" diff --exit-code HEAD
done
check_hash c3cd94a9efc894bf8f24e93731af37ea18ca33f36abf542b6753b84c8a111c5e "$W/c3/$UNIT"
check_hash 54d597d724997b931d936f3e9a94451f44fd74fbdda0160344a899ac27a3df94 "$W/c4/$UNIT"
for path in \
  test/mormot2tests.dpr \
  test/test.orm.sqlite3.pas \
  test/test.orm.threads.pas \
  src/tools/ecc/mormot.tools.ecc.pas \
  src/tools/jop/mormot.tools.jop.pas; do
  cmp "$W/official/$path" "$W/c3/$path"
  cmp "$W/official/$path" "$W/c4/$path"
done

# The test DPR references ECC and JOP through relative Windows-style paths.
# Add both source directories explicitly so FPC resolves these units on Linux.
# The upstream test project defaults to static SQLite. NOSQLITE3STATIC is
# deliberate here so all three revisions use the pinned dynamic SQLite alt1.
UNITS=
INCLUDES=
SUPPRESS_WARN='-vm11047,6058,6018,5093,5092,5091,5060,5058,5057,5044,5028,5024,5023,4082,4081,4079,4056,4055,3175,3177,3187,3124,3123,5059,5033,5036,5043,5037,5089,5090'
printf 'variant\tgroups\tassertions\tfailed\texit\tverdict\n' > "$RUN/results.tsv"

for variant in official c3 c4; do
  SRC="$W/$variant/src"
  UNITS="$SRC/app;$SRC/core;$SRC/crypt;$SRC/db;$SRC/lib;$SRC/net;$SRC/orm;$SRC/rest;$SRC/soa;$SRC/script;$SRC/misc;$SRC/tools/mget;$SRC/tools/ecc;$SRC/tools/jop"
  INCLUDES="$SRC;$SRC/core;$SRC/net"
  BIN="$RT/$variant"
  mkdir -p "$BIN/lib" "$BIN/data" "$RT/tmp/$variant"
  echo "===== BUILD $variant ====="
  "$FPC_BIN" -MDelphi -Sci -Ci -g -gl -gw2 -Xg \
    -k'-rpath=$ORIGIN' -k"-L$BIN" \
    -Tlinux -Px86_64 \
    -O3 -dFPC_NO_DEFAULT_MEMORYMANAGER -dFPC_X64MM \
    -dFPCMM_SERVER -dFPCMM_REPORTMEMORYLEAKS -dNOSQLITE3STATIC \
    -CX -XX -veiq -v-n-h- $SUPPRESS_WARN \
    -Fi"$INCLUDES" -Fu"$UNITS" \
    -Fl"$W/$variant/static/x86_64-linux" \
    -FU"$BIN/lib" -FE"$BIN" -o"$BIN/mormot2tests" \
    -B -Se1 "$W/$variant/test/mormot2tests.dpr" \
    > "$RUN/$variant-build.log" 2>&1 ||
    { tail -n 100 "$RUN/$variant-build.log"; stop "Build $variant failed"; }
  sha256sum "$BIN/mormot2tests" > "$RUN/$variant-binary.sha256"
  ldd "$BIN/mormot2tests" > "$RUN/$variant-ldd.log"
  if grep -Fq 'not found' "$RUN/$variant-ldd.log"; then
    cat "$RUN/$variant-ldd.log"
    stop "Unresolved runtime library for $variant"
  fi
  echo "===== RUN $variant --nontp --fullthreads ====="
  rc=0
  (
    cd "$BIN"
    export TMPDIR="$RT/tmp/$variant"
    timeout 900 ./mormot2tests --nontp --fullthreads
  ) > "$RUN/$variant-test.log" 2>&1 || rc=$?
  printf '%s\n' "$rc" > "$RUN/$variant-exit.txt"
  if [[ "$rc" != 0 ]]; then
    tail -n 100 "$RUN/$variant-test.log"
    stop "Official headless suite failed for $variant (exit $rc)"
  fi
  if ! grep -Fq 'OpenSSL 4.1.1' "$RUN/$variant-test.log"; then
    tail -n 80 "$RUN/$variant-test.log"
    stop "OpenSSL 4.1.1 not reported by $variant test executable"
  fi
  if ! grep -Fq '3.54.1' "$RUN/$variant-test.log"; then
    tail -n 80 "$RUN/$variant-test.log"
    stop "SQLite 3.54.1 not reported by $variant test executable"
  fi
  sha256sum -c "$RUN/$variant-binary.sha256"
  git -C "$W/$variant" diff --exit-code HEAD
done

python3 -I - "$RUN" <<'PY'
import csv
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
rows = []
reference_group_names = None
for variant in ("official", "c3", "c4"):
    text = (root / f"{variant}-test.log").read_text(errors="replace")
    groups = re.findall(
        r"Total failed:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)\s*-\s*(.+?)\s+(PASSED|FAILED)",
        text)
    overall = re.findall(
        r"Total assertions failed for all test suits:\s*([\d][\d, .'\u00a0]*)\s*/\s*([\d][\d, .'\u00a0]*)",
        text)
    if len(overall) != 1:
        raise SystemExit(f"{variant}: expected one overall summary, found {len(overall)}")
    if len(groups) != 21:
        raise SystemExit(f"{variant}: expected 21 group summaries, found {len(groups)}")
    def number(value):
        return int(re.sub(r"\D", "", value))
    group_names = [name.strip() for _, _, name, _ in groups]
    if reference_group_names is None:
        reference_group_names = group_names
    elif group_names != reference_group_names:
        raise SystemExit(f"{variant}: test group names differ from official baseline")
    group_failed = sum(number(failed) for failed, _, _, _ in groups)
    group_assertions = sum(number(assertions) for _, assertions, _, _ in groups)
    overall_failed, overall_assertions = map(number, overall[0])
    if any(number(failed) != 0 or status != "PASSED"
           for failed, _, _, status in groups):
        raise SystemExit(f"{variant}: one or more test groups failed")
    if group_failed != overall_failed or group_assertions != overall_assertions:
        raise SystemExit(f"{variant}: group totals do not reconcile with overall summary")
    if overall_failed != 0 or overall_assertions <= 0:
        raise SystemExit(f"{variant}: nonzero failures or zero assertions")
    if "! All tests passed successfully." not in text:
        raise SystemExit(f"{variant}: success terminator missing")
    rows.append({
        "variant": variant,
        "groups": len(groups),
        "assertions": overall_assertions,
        "failed": overall_failed,
        "exit": int((root / f"{variant}-exit.txt").read_text().strip()),
        "verdict": "PASS",
    })

with (root / "results.tsv").open("a", newline="") as f:
    w = csv.DictWriter(f, fieldnames=rows[0].keys(), delimiter="\t")
    w.writerows(rows)

assert all(row["exit"] == 0 and row["failed"] == 0 for row in rows)
print("C4-01C OFFICIAL HEADLESS GATE PASS")
for row in rows:
    print(f'{row["variant"]}: {row["assertions"]:,} assertions; '
          f'{row["groups"]} groups; {row["failed"]} failed')
PY

cat "$RUN/results.tsv"
echo '===== C4-01C OFFICIAL HEADLESS COMPARISON COMPLETE ====='
echo 'Final source/lifecycle review remains required before C4-01 closure.'
