#!/usr/bin/env bash
# C4-02B: native equivalence plus paired C4 baseline/candidate benchmark.
# Candidate only skips a prefix proven clean while StorageLock is held.
set -Eeuo pipefail

ROOT="$HOME/MyProjects/Dev-Projects"
EVID="$ROOT/labs/mormot2-labs/build/evidence"
WTROOT="$ROOT/worktrees"

BASE=724ad6d540561ebf7f5136f9fc1cbd7041fd6a07
CAND=4057ba7ec219c60e0e183d0115647e35c4698cb1
LABS=05858a54e9f58eb3ce92b327a66bb7d2e0046190

BASE_BRANCH=research/restmemory-c4
CAND_BRANCH=research/restmemory-c4-02b
LABS_BRANCH=feature/lab-restmemory-c4-02b

UNIT=src/orm/mormot.orm.storage.pas
LAB=53e-restmemory-tracking
SQLID='2026-10-16 14:45:20 555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1'
STATIC="${RESTMEMORY_STATIC_DIR:-$ROOT/pascal/mORMot2-upstream/static/x86_64-linux}"

mkdir -p "$EVID" "$WTROOT"
RUN="$(mktemp -d "$EVID/RESTMEMORY-C4-02B-$(date +%Y%m%d-%H%M%S)-XXXXXXXX")"
W=
TEE_PID=

stop() { echo "STOP: $*" >&2; exit 1; }
check_hash() { printf '%s  %s\n' "$1" "$2" | sha256sum -c -; }

finish() {
  local rc=$?
  trap - EXIT
  set +e
  if [[ -n "$TEE_PID" ]]; then
    exec 1>&3 2>&4 3>&- 4>&-
    wait "$TEE_PID" || rc=1
  fi
  echo "$rc" > "$RUN/gate-exit.txt"
  if tar -cJf "$RUN.tar.xz" -C "$(dirname "$RUN")" "$(basename "$RUN")" &&
     sha256sum "$RUN.tar.xz" > "$RUN.tar.xz.sha256"; then
    printf '\nEVIDENCE: %s\nCHECKSUM: %s\nEXIT=%s\n' "$RUN.tar.xz" "$RUN.tar.xz.sha256" "$rc"
  else
    rc=1
    echo 'ERROR: evidence packaging failed' >&2
  fi
  if [[ "$rc" == 0 && -n "$W" && -d "$W" && "$W" == "$WTROOT"/restmemory-c4-02b-* ]]; then
    rm -rf -- "$W"
  elif [[ -n "$W" && -d "$W" ]]; then
    printf 'WORKTREES_RETAINED: %s\n' "$W"
  fi
  exit "$rc"
}
trap finish EXIT

exec 3>&1 4>&2
exec > >(tee "$RUN/gate.log" >&3) 2>&1
TEE_PID=$!
cp -- "$(realpath -e "$0")" "$RUN/runner.sh"

exec 9>"$WTROOT/restmemory-c4-02b.lock"
flock -n 9 || stop 'Another C4-02B qualification is active'

export GIT_TERMINAL_PROMPT=0 GIT_PAGER=cat PAGER=cat
export FPC_BIN
FPC_BIN="$(command -v "${FPC_BIN:-fpc}")" || stop 'FPC launcher not found'
[[ "$("$FPC_BIN" -iV)" == 3.2.5 ]] || stop 'Expected FPC 3.2.5'

PPC="$("$FPC_BIN" -PB)"
PPC="$(command -v "$PPC")" || stop 'Cannot resolve ppcx64 reported by FPC -PB'

check_hash 1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b "$FPC_BIN"
check_hash cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13 "$PPC"

if [[ -n "${RESTMEMORY_SQLITE_LIB_DIR:-}" ]]; then
  export LD_LIBRARY_PATH="$RESTMEMORY_SQLITE_LIB_DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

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
assert fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(info)) and info.name, 'dladdr failed'
print(Path(info.name.decode()).resolve(strict=True))
PY
)" || stop 'SQLite loader/source-ID preflight failed'

check_hash 99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a "$SQLITE_LIB"
check_hash 4286a0a1d3017f7f097d6e366cf0ff1e81e37d17581f09b416705a524f967592 "$STATIC/sha512-x64sse4.o"
check_hash 62c2df45f259811ad0bda3411d9f4c4740073cf89e3ab439455b5a8b0674bfb3 "$STATIC/crc32c64.o"
check_hash 195cc3c854a5abeb71be6b54247e31f7f48a102e758fd95f5f7aeb95548020e5 "$STATIC/libdeflatepas.a"

for obj in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
  [[ -s "$STATIC/$obj" ]] || stop "Missing static dependency: $STATIC/$obj"
done

if pgrep -x ppcx64 >/dev/null || pgrep -x lazbuild >/dev/null; then
  stop 'Another FPC/Lazarus build is active; run this gate alone'
fi

W="$(mktemp -d "$WTROOT/restmemory-c4-02b-XXXXXXXX")"

{
  date -Is
  hostname
  uname -a
  lscpu
  uptime
  printf 'BASE=%s\nCAND=%s\nLABS=%s\n' "$BASE" "$CAND" "$LABS"
  printf 'BASE_BRANCH=%s\nCAND_BRANCH=%s\nLABS_BRANCH=%s\nWORKTREES=%s\n' \
    "$BASE_BRANCH" "$CAND_BRANCH" "$LABS_BRANCH" "$W"
  sha256sum "$FPC_BIN" "$PPC" "$SQLITE_LIB" \
    "$STATIC/sha512-x64sse4.o" "$STATIC/crc32c64.o" "$STATIC/libdeflatepas.a" "$RUN/runner.sh"
  if [[ -r /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]]; then
    printf 'cpu_governor='
    cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
  fi
  if command -v sensors >/dev/null; then sensors || true; fi
} > "$RUN/provenance.log"

echo '===== ISOLATED SOURCE CHECKOUTS ====='
git clone --bare --single-branch --branch "$BASE_BRANCH" \
  https://github.com/slapshot/mORMot2.git "$W/base.git"
git clone --bare --single-branch --branch "$CAND_BRANCH" \
  https://github.com/slapshot/mORMot2.git "$W/candidate.git"
git clone --bare --single-branch --branch "$LABS_BRANCH" \
  https://github.com/slapshot/mormot2-labs.git "$W/labs.git"

[[ "$(git --git-dir="$W/base.git" rev-parse "$BASE")" == "$BASE" ]] || stop 'Baseline commit missing'
[[ "$(git --git-dir="$W/candidate.git" rev-parse "$CAND^")" == "$BASE" ]] || stop 'Candidate is not a direct child of baseline'
[[ "$(git --git-dir="$W/candidate.git" diff --name-only "$BASE" "$CAND")" == "$UNIT" ]] || stop 'Unexpected framework diff'
git --git-dir="$W/candidate.git" \
  -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol \
  diff --check "$BASE" "$CAND"

[[ "$(git --git-dir="$W/labs.git" rev-parse "$LABS")" == "$LABS" ]] || stop 'Labs benchmark revision mismatch'

git --git-dir="$W/base.git" worktree add --detach "$W/base" "$BASE"
git --git-dir="$W/candidate.git" worktree add --detach "$W/candidate" "$CAND"
git --git-dir="$W/labs.git" worktree add --detach "$W/labs-base" "$LABS"
git --git-dir="$W/labs.git" worktree add --detach "$W/labs-candidate" "$LABS"

for variant in base candidate; do
  mkdir -p "$W/$variant/static/x86_64-linux"
  for obj in sha512-x64sse4.o crc32c64.o libdeflatepas.a; do
    install -m 0644 "$STATIC/$obj" "$W/$variant/static/x86_64-linux/$obj"
    cmp "$STATIC/$obj" "$W/$variant/static/x86_64-linux/$obj"
  done
  git -C "$W/$variant" diff --exit-code HEAD
  git -C "$W/labs-$variant" diff --exit-code HEAD
done

[[ "$(git hash-object --no-filters "$W/base/$UNIT")" == 81fad3608b057f47b2415cb866b0e97faabfad0e ]] || stop 'Baseline source blob mismatch'
[[ "$(git hash-object --no-filters "$W/candidate/$UNIT")" == e997c78c39fafbdb66f9f77303f0a13a23e4b7f3 ]] || stop 'Candidate source blob mismatch'

export LAB_SQLITE_MODE=dynamic LAB_MEMORY_MANAGER=rtl LAB_RESTMEMORY_C1=1
printf 'variant\tprofile\tprobe\tassertions\tfailed\texit\theap\tverdict\n' > "$RUN/results.tsv"
BAD=0

run_probe() {
  local variant="$1" profile="$2" probe="$3" expected="$4" bin="$5"
  local d="$RUN/$variant/$profile/$probe" rc=0 heap=NA verdict=FAIL observed=-1 failed=-1
  local -a args=() summaries=()
  mkdir -p "$d"
  [[ "$probe" == ordinary ]] || args=("$probe")
  (cd "$d"; HEAPTRC="log=$d/heaptrc.log" timeout 180 "$bin" "${args[@]}") > "$d/test.log" 2>&1 || rc=$?
  mapfile -t summaries < <(grep -oE 'NATIVE_RESULT assertions=[0-9]+ failed=[0-9]+ cases_failed=[0-9]+' "$d/test.log" || true)
  if [[ ${#summaries[@]} == 1 && "${summaries[0]}" =~ assertions=([0-9]+)\ failed=([0-9]+) ]]; then
    observed="${BASH_REMATCH[1]}"
    failed="${BASH_REMATCH[2]}"
  fi
  if [[ "$profile" == debug ]]; then
    heap=FAIL
    if [[ -f "$d/heaptrc.log" ]] && grep -Eq '^[[:space:]]*0[[:space:]]+unfreed memory blocks' "$d/heaptrc.log"; then
      heap=PASS
    fi
  fi
  if [[ "$rc" == 0 && ${#summaries[@]} == 1 && "${summaries[0]}" == "NATIVE_RESULT assertions=$expected failed=0 cases_failed=0" && "$heap" != FAIL ]] &&
     grep -Fq 'All tests passed successfully.' "$d/test.log" &&
     grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$d/test.log"; then
    verdict=PASS
  else
    BAD=1
    tail -n 35 "$d/test.log"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$variant" "$profile" "$probe" "$observed" "$failed" "$rc" "$heap" "$verdict" >> "$RUN/results.tsv"
  echo "$variant / $profile / $probe: $verdict ($observed/$expected)"
}

for variant in base candidate; do
  if [[ "$variant" == base ]]; then
    MORMOT="$W/base"
    LABROOT="$W/labs-base"
    SHA="$BASE"
  else
    MORMOT="$W/candidate"
    LABROOT="$W/labs-candidate"
    SHA="$CAND"
  fi
  export MORMOT_DIR="$MORMOT" LAB_MORMOT_SHA="$SHA"

  for profile in debug benchmark; do
    export LAB_BUILD_PROFILE="$profile"
    d="$RUN/$variant/$profile"
    mkdir -p "$d/compiler-cwd"
    echo "===== BUILD $variant $profile ====="
    (cd "$d/compiler-cwd"; bash "$LABROOT/scripts/build-labs.sh" "$LAB") > "$d/build.log" 2>&1 ||
      { tail -n 80 "$d/build.log"; stop "Build $variant $profile"; }

    if [[ "$profile" == debug ]]; then
      bin="$LABROOT/build/labs/$LAB/$LAB"
    else
      bin="$LABROOT/build/benchmarks/$LAB/$LAB"
    fi
    [[ -x "$bin" ]] || stop "Missing $variant/$profile executable"
    sha256sum "$bin" > "$d/binary.sha256"
    ldd "$bin" > "$d/ldd.log"
    if grep -Fq 'not found' "$d/ldd.log"; then
      cat "$d/ldd.log"
      stop "Unresolved runtime library: $variant/$profile"
    fi

    while read -r probe expected; do
      run_probe "$variant" "$profile" "$probe" "$expected" "$bin"
    done <<'PROBES'
ordinary 11
mask-diagnostic 84
mask-direct 12
engine-mask 17
c1-blocked 21
c1-resolve 33
c1-concurrent 58
c1-capture 34
issue3 6
empty-deletion 17
delete-logger 6
c3-edge 21
c4-edge 107
PROBES

    sha256sum -c "$d/binary.sha256"
  done
done

cat "$RUN/results.tsv"
(( BAD == 0 )) || stop 'Native regression mismatch'

python3 -I - "$RUN/results.tsv" <<'PY'
import csv
import sys

with open(sys.argv[1]) as f:
    rows = list(csv.DictReader(f, delimiter='\t'))

assert len(rows) == 52, len(rows)
for variant in ('base', 'candidate'):
    for profile in ('debug', 'benchmark'):
        group = [r for r in rows if r['variant'] == variant and r['profile'] == profile]
        assert len(group) == 13
        assert len({r['probe'] for r in group}) == 13
        assert sum(int(r['assertions']) for r in group) == 427
        assert all(r['verdict'] == 'PASS' and r['failed'] == '0' and r['exit'] == '0' for r in group)
        if profile == 'debug':
            assert all(r['heap'] == 'PASS' for r in group)
        else:
            assert all(r['heap'] == 'NA' for r in group)

print('NATIVE_GATE PASS: 1708/1708 assertions; 52 executions; 26 debug HeapTrc reports')
PY

for variant in base candidate; do
  for profile in debug benchmark; do
    sha256sum -c "$RUN/$variant/$profile/binary.sha256"
  done
done

run_sample() {
  local variant="$1" rows="$2" rep="$3" order="$4"
  local LABROOT BIN D rc=0
  if [[ "$variant" == base ]]; then
    LABROOT="$W/labs-base"
  else
    LABROOT="$W/labs-candidate"
  fi
  BIN="$LABROOT/build/benchmarks/$LAB/$LAB"
  D="$RUN/bench/$variant/$rows/$rep"
  mkdir -p "$D"

  printf '\n===== RUN %s rows=%s repetition=%s order=%s%s =====\n' \
    "$variant" "$rows" "$rep" "$order" "$([[ "$rep" == 0 ]] && echo ' WARMUP' || true)"

  if (cd "$D" && timeout 300 "$BIN" flush-bench "$rows" "$order") 2>&1 | tee "$D/test.log"; then
    rc=0
  else
    rc=${PIPESTATUS[0]}
  fi
  [[ "$rc" == 0 ]] || stop "Benchmark failed: $variant/$rows/$rep (exit $rc)"
  grep -Fxq "SQLITE_SOURCE_ID $SQLID" "$D/test.log" || stop 'SQLite source ID mismatch'
  [[ "$(grep -c '^FLUSH_BENCH ' "$D/test.log")" == 1 ]] || stop 'Expected one FLUSH_BENCH row'
  [[ "$(grep -c '^FLUSH_POSITION_BENCH ' "$D/test.log")" == 1 ]] || stop 'Expected one FLUSH_POSITION_BENCH row'
  [[ "$(grep -c '^FLUSH_ORDER ' "$D/test.log")" == 1 ]] || stop 'Expected one FLUSH_ORDER row'
  grep -Eq "^FLUSH_ORDER order=$order " "$D/test.log" || stop 'Benchmark order mismatch'
  grep -E '^(FLUSH_BENCH|FLUSH_POSITION_BENCH|FLUSH_ORDER) ' "$D/test.log"
}

echo '===== C4 BASELINE / C4-02B PAIRED BENCHMARK ====='
echo 'Sizes: 1k / 10k / 100k · one warmup + 24 matched pairs · six balanced position orders'
for rows in 1000 10000 100000; do
  for rep in $(seq 0 24); do
    order=$((rep % 6))
    if (( rep == 0 || rep % 2 == 1 )); then
      variants=(base candidate)
    else
      variants=(candidate base)
    fi
    for variant in "${variants[@]}"; do
      run_sample "$variant" "$rows" "$rep" "$order"
    done
  done
done

python3 -I - "$RUN" <<'PY'
import csv
import re
import statistics as stats
import sys
from pathlib import Path

root = Path(sys.argv[1])
base_re = re.compile(
    r'^FLUSH_BENCH rows=(\d+) sparse_rows=(\d+) insert_us=(\d+) sparse_us=(\d+) dense_us=(\d+) idle100_us=(\d+)$',
    re.M)
pos_re = re.compile(
    r'^FLUSH_POSITION_BENCH rows=(\d+) first_dirty_us=(\d+) middle_dirty_us=(\d+) last_dirty_us=(\d+) sparse_tail_us=(\d+)$',
    re.M)
order_re = re.compile(r'^FLUSH_ORDER order=(\d+) positions=([^ ]+) sparse=(head-tail|tail-head)$', re.M)
hwm_re = re.compile(r'^BENCH_MEMORY after_idle VmHWM:\s+(\d+)\s+kB$', re.M)

metrics = (
    'insert_us', 'sparse_head_us', 'dense_us',
    'first_dirty_us', 'middle_dirty_us', 'last_dirty_us',
    'sparse_tail_us', 'idle100_us', 'peak_rss_kib'
)
data = {}
position_orders = (
    'single-first,single-middle,single-last',
    'single-first,single-last,single-middle',
    'single-middle,single-first,single-last',
    'single-middle,single-last,single-first',
    'single-last,single-first,single-middle',
    'single-last,single-middle,single-first',
)

with (root / 'samples.tsv').open('w', newline='') as f:
    writer = csv.writer(f, delimiter='\t', lineterminator='\n')
    writer.writerow(('variant', 'rows', 'rep', 'order', 'sparse_rows', *metrics))
    for n in (1000, 10000, 100000):
        for rep in range(25):
            expected_order = rep % 6
            for variant in ('base', 'candidate'):
                log = (root / 'bench' / variant / str(n) / str(rep) / 'test.log').read_text()
                a, b, o, h = base_re.findall(log), pos_re.findall(log), order_re.findall(log), hwm_re.findall(log)
                assert len(a) == len(b) == len(o) == len(h) == 1, (variant, n, rep)
                rows, sparse, insert, sparse_head, dense, idle = map(int, a[0])
                pn, first, middle, last, sparse_tail = map(int, b[0])
                order, positions, sparse_order = o[0]
                peak = int(h[0])
                assert rows == pn == n and sparse == n // 100
                assert int(order) == expected_order
                assert positions == position_orders[expected_order]
                expected_sparse = 'head-tail' if expected_order % 2 == 0 else 'tail-head'
                assert sparse_order == expected_sparse
                values = [insert, sparse_head, dense, first, middle, last, sparse_tail, idle, peak]
                assert min(values) > 0
                data[n, variant, rep] = values
                writer.writerow((variant, n, rep, expected_order, sparse, *values))

with (root / 'summary.tsv').open('w', newline='') as f:
    writer = csv.writer(f, delimiter='\t', lineterminator='\n')
    writer.writerow((
        'rows', 'metric', 'base_median', 'candidate_median',
        'paired_median_change_pct', 'paired_q1_pct', 'paired_q3_pct',
        'candidate_slower_pairs', 'candidate_faster_pairs'
    ))
    for n in (1000, 10000, 100000):
        for i, metric in enumerate(metrics):
            base = [data[n, 'base', rep][i] for rep in range(1, 25)]
            cand = [data[n, 'candidate', rep][i] for rep in range(1, 25)]
            paired = [100.0 * (b / a - 1.0) for a, b in zip(base, cand)]
            q1, q3 = stats.quantiles(paired, n=4, method='inclusive')[0], stats.quantiles(paired, n=4, method='inclusive')[2]
            slower = sum(x > 0 for x in paired)
            faster = sum(x < 0 for x in paired)
            writer.writerow((
                n, metric, f'{stats.median(base):.2f}', f'{stats.median(cand):.2f}',
                f'{stats.median(paired):.3f}', f'{q1:.3f}', f'{q3:.3f}', slower, faster
            ))

print('\n===== C4-02B SUMMARY (paired candidate vs C4 baseline; negative = faster) =====')
print((root / 'summary.tsv').read_text(), end='')
print('C4-02B GATE PASS: native SQL oracles, 1708 assertions, and 24 matched pairs per size.')
print('Review sparse and single-row workloads separately; no automatic acceptance threshold is implied.')
PY

for variant in base candidate; do
  for profile in debug benchmark; do
    sha256sum -c "$RUN/$variant/$profile/binary.sha256"
  done
done

if command -v sensors >/dev/null; then
  sensors > "$RUN/temperature-after.txt" || true
fi

echo '===== C4-02B COMPLETE ====='
echo "SAMPLES: $RUN/samples.tsv"
echo "SUMMARY: $RUN/summary.tsv"
echo 'Framework worktrees were isolated; no branch merge or upstream push was performed.'
