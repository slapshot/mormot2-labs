#!/usr/bin/env python3
"""R7E debug regressions on the retained ABD and ABC1D framework candidates."""
import argparse
import csv
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
from datetime import datetime

ROOT = Path(__file__).resolve().parents[1]
BRANCH = 'feature/lab-restmemory-01'
FPC = '/usr/local/bin/fpc'
FPC_SHA = '1720852b9415e8db1257310527223fd2868e0c3246f2e4756acfb59e19bcc07b'
PPC_SHA = 'cc98884fbf4e26649a7c3910112c1b9cb74f2563a365335686500ce1ee143e13'
SQLITE_SHA = '99ad85c87b9c2a461a670a1db545ca17b29d9208fe4e2887a5ff6942f2c2e61a'
SQLITE_SOURCE_ID = ('2026-10-16 14:45:20 '
                    '555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6alt1')
SQLITE_VERSION = '3.54.1'
VARIANTS = {
    'abd': ('276b2de765ceab2963494304eb76318c7d8dd7a0',
            '37b28c0a2f88a062ae572f0d40a5e4ce1740cf91'),
    'abc1d': ('150a8b5d70bb199751e053aa021cc53fc5fb8c2d',
              '09a975734603a54ec7379bd2933c5eb38db562f0'),
}
TRACKING_LAB = '53e-restmemory-tracking'
JOBS = 8

# R5B's suite list. Counts come from the successful native Check paths,
# including Check calls in helpers and loops, before any R7E execution.
NATIVE = {
    '03-orm-sqlite': 3,
    '05-transactions': 8,
    '12-sqlite-persistence': 11,
    '23-sqlite-orm': 6 * 3 + 3,
    '23b2-cache-consistency': 9 * 2,
    '23c-single-writer': 9 + 3,
    '23c2-timed-batch': 2 * (8 + 1) + 3,
    '23d-populated-db': 3 * 3 * 3,
    '23e-relational-queries': 5 * 2 + 1,
    '23f-backup-recovery': 6 + 1 + 1,
    '53a-restmemory-crud': 11 + 3,
    '53b-restmemory-storage': 7 + 6,
    '53c-restmemory-benchmark': 1 + 100 * 3 + 1,
    '53d-restmemory-snapshot': 9 + 2 * 5,
    TRACKING_LAB: 9 + 2,
}
LEGACY_CONSOLE = {'03-orm-sqlite', '05-transactions', '12-sqlite-persistence'}
# Native R7D5 counts. The benchmark workload and old retry-contract probes
# remain available in their historical gates.
D_PROBES = {'mask-diagnostic': 30 + 21 + 33, 'mask-direct': 6 + 6, 'engine-mask': 12 + 5}
C1_PROBES = {'c1-blocked': 8 + 8 + 5, 'c1-resolve': 14 + 10 + 9,
             'c1-concurrent': 17 + 24 + 17, 'c1-capture': 2 * 17}

# Run in a child so dlopen sees the same loader environment as the Labs.
SQLITE_PREFLIGHT = '''
import ctypes as C
import json
from pathlib import Path

class Info(C.Structure):
    _fields_ = [('name', C.c_char_p), ('base', C.c_void_p),
                ('symbol', C.c_char_p), ('address', C.c_void_p)]

lib = C.CDLL('libsqlite3.so.0')
lib.sqlite3_sourceid.restype = C.c_char_p
lib.sqlite3_libversion.restype = C.c_char_p
fn = C.CDLL(None).dladdr
fn.argtypes = [C.c_void_p, C.POINTER(Info)]
fn.restype = C.c_int
info = Info()
if not fn(C.cast(lib.sqlite3_sourceid, C.c_void_p), C.byref(info)) or not info.name:
    raise SystemExit('dladdr could not locate SQLite')
print(json.dumps({'path': str(Path(info.name.decode()).resolve(strict=True)),
                  'source_id': lib.sqlite3_sourceid().decode(),
                  'version': lib.sqlite3_libversion().decode()}))
'''


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def git(root, *args):
    return subprocess.check_output(['git', '--no-optional-locks', '-C', root, *args],
                                   text=True).strip()


def sha256(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def save_json(path, value):
    path.write_text(json.dumps(value, indent=2) + '\n')


def preflight(candidate_root, env, provenance):
    revision = git(ROOT, 'rev-parse', 'HEAD')
    branch = git(ROOT, 'symbolic-ref', '--short', 'HEAD')
    require(branch == BRANCH, f'Expected Labs branch {BRANCH}, got {branch}')
    require(not git(ROOT, 'status', '--porcelain', '--untracked-files=all', '--',
                    'labs', 'scripts/build-labs.sh', 'scripts/test-native.sh',
                    'scripts/native-suites.txt'), 'Labs build and test sources differ from HEAD')
    registry = dict(line.split('|') for line in git(
        ROOT, 'show', f'{revision}:scripts/native-suites.txt').splitlines() if line)
    require(all(registry.get(lab) == 'none' for lab in NATIVE),
            'R7E requires the registered no-argument suite for each selected lab')
    provenance.update(labs_revision=revision, labs_branch=branch, framework={})
    for variant, (head, parent) in VARIANTS.items():
        candidate = candidate_root / f'mormot2-{variant}'
        require(str(candidate) == git(candidate, 'rev-parse', '--show-toplevel'),
                f'Not an exact framework worktree root: {candidate}')
        require((git(candidate, 'rev-parse', 'HEAD'), git(candidate, 'rev-parse', 'HEAD^'))
                == (head, parent), f'{variant} revision or parent mismatch')
        require(not git(candidate, 'status', '--porcelain', '--untracked-files=all'),
                f'{variant} framework worktree has local changes')
        require(not git(candidate, 'status', '--porcelain', '--ignored',
                        '--untracked-files=all', '--', 'src'),
                f'{variant} framework src contains local build inputs')
        provenance['framework'][variant] = {'path': str(candidate), 'revision': head,
                                            'parent': parent}

    require(sha256(FPC) == FPC_SHA, 'FPC launcher SHA256 differs from R7D5/R7D6')
    version, compiler, cpu, target = [subprocess.check_output([FPC, flag], env=env,
                                      text=True).strip() for flag in ('-iV', '-PB', '-iTP', '-iTO')]
    require((version, cpu, target) == ('3.2.5', 'x86_64', 'linux'),
            'Expected the FPC 3.2.5 x86_64 Linux toolchain')
    require(sha256(compiler) == PPC_SHA, 'FPC x86_64 backend SHA256 mismatch')
    provenance['fpc'] = {'path': FPC, 'version': version, 'sha256': FPC_SHA,
                         'backend': compiler, 'backend_sha256': PPC_SHA,
                         'cpu': cpu, 'target': target}
    sqlite = json.loads(subprocess.check_output([sys.executable, '-c', SQLITE_PREFLIGHT],
                                               env=env, text=True))
    require(sqlite['version'] == SQLITE_VERSION and sqlite['source_id'] == SQLITE_SOURCE_ID,
            'SQLite version or source ID differs from R7D5/R7D6')
    require(sha256(sqlite['path']) == SQLITE_SHA, 'SQLite library SHA256 differs from R7D5/R7D6')
    provenance['sqlite'] = dict(sqlite, sha256=SQLITE_SHA, mode='dynamic')


def check_processes():
    """Best-effort local check in addition to the workstation idle confirmation."""
    executables = re.compile(r'(fpc|ppc(x64|386|a64|arm)|cc1(plus)?|clang(-[0-9]+)?|'
                             r'gcc|g\+\+|rustc|make|gmake|cmake|ninja|'
                             r'pgbench|sysbench|hyperfine|fio)(\.exe)?')
    scripts = re.compile(r'(benchmark[-_].*|qualify-restmemory.*|build-labs|test-native)\.(py|sh)')
    for process in Path('/proc').iterdir():
        if not process.name.isdecimal() or int(process.name) == os.getpid():
            continue
        try:
            argv = (process / 'cmdline').read_bytes().decode(errors='replace').split('\0')
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
        exe = Path(argv[0]).name
        script = exe if scripts.fullmatch(exe) else ''
        if re.fullmatch(r'(bash|sh|dash|zsh|python(?:[0-9]+(?:\.[0-9]+)*)?)', exe):
            args = argv[1:]
            while args and args[0] in ('-u', '-B', '-O', '-OO', '-e', '-x', '-ex'):
                args = args[1:]
            if args and args[0] == '--':
                args = args[1:]
            if args and scripts.fullmatch(Path(args[0]).name):
                script = Path(args[0]).name
        if executables.fullmatch(exe) or script:
            raise RuntimeError(f'Another build or benchmark is visible (PID {process.name}, '
                               f'{script or exe}, executable={exe})')


def isolate_labs(workspace, revision):
    # The source branch's Git metadata can be read-only. Register the detached
    # worktrees in a local clone, with all objects copied from Labs.
    mirror = workspace / 'labs-clone'
    subprocess.run(['git', 'clone', '--local', '--no-hardlinks', '--no-checkout',
                    '--single-branch', '--branch', BRANCH, ROOT, mirror], check=True)
    require(git(mirror, 'rev-parse', 'HEAD') == revision, 'Labs branch moved during preflight')
    for variant in VARIANTS:
        labs = workspace / f'labs-{variant}'
        git(mirror, 'worktree', 'add', '--detach', labs, revision)
        require(git(labs, 'rev-parse', 'HEAD') == revision and
                not git(labs, 'status', '--porcelain'), f'{variant} Labs worktree mismatch')


def build_variant(labs, variant, framework, env, evidence):
    print(f'{variant}: compiling {len(NATIVE)} debug binaries with {JOBS} workers', flush=True)
    command = [sys.executable, evidence / 'benchmark-build.py', '--labs-root', labs,
               '--jobs', str(JOBS), '--repeat', '1', '--color', 'never', '--labs', *NATIVE]
    if variant == 'abc1d':
        command.append('--restmemory-c1')
    output = evidence / variant
    output.mkdir()
    build_env = dict(env, MORMOT_DIR=framework['path'], LAB_MORMOT_SHA=framework['revision'])
    with (output / 'build-driver.log').open('wb') as log:
        result = subprocess.run(command, env=build_env, stdout=log, stderr=subprocess.STDOUT)
    (output / 'build-driver-exit.txt').write_text(f'{result.returncode}\n')
    builds = list((labs / 'build' / 'evidence').glob('LAB-BUILD-TIMING-*'))
    require(len(builds) == 1, f'{variant} build manifest absent or ambiguous')
    shutil.copytree(builds[0], output / 'build')
    manifest = json.loads((output / 'build' / 'results.json').read_text())
    require(manifest['lab_revision'] == git(labs, 'rev-parse', 'HEAD') and
            not manifest['lab_status'] and manifest['mormot_revision'] == framework['revision'] and
            manifest['fpc'] == '3.2.5' and manifest['sqlite_mode'] == 'dynamic' and
            manifest['jobs'] == [JOBS] and manifest['labs'] == list(NATIVE) and
            manifest.get('restmemory_c1') == (TRACKING_LAB if variant == 'abc1d' else None) and
            len(manifest['runs']) == 1, f'{variant} incomplete build provenance')
    phase = manifest['runs'][0]
    builds = {item['lab']: item for item in phase['results']}
    require(set(builds) == set(NATIVE) and len(phase['results']) == len(NATIVE),
            f'{variant} unexpected build result matrix')
    binaries = {}
    for lab in NATIVE:
        binary = labs / 'build' / 'labs' / lab / lab
        item = builds[lab]
        if item['exit_code'] == 0 and item['ok'] and os.access(binary, os.X_OK):
            binaries[lab] = sha256(binary)
    (output / 'binaries.sha256').write_text(''.join(f'{digest}  {lab}/{lab}\n'
                                                   for lab, digest in binaries.items()))
    return phase['seconds'], result.returncode, binaries


def report_counts(log, legacy):
    summaries = re.findall(r'Total assertions failed for all test suits:\s*'
                           r'([\d,.]+)\s*/\s*([\d,.]+)', log)
    if len(summaries) != 1:
        return None, None, None, False
    failed, count = [int(re.sub(r'[,.]', '', number)) for number in summaries[0]]
    details = re.findall(r'^NATIVE_RESULT assertions=(\d+) failed=(\d+) cases_failed=(\d+)$',
                         log, re.MULTILINE)
    if legacy and not details:
        return count, failed, None, True
    if len(details) != 1:
        return count, failed, None, False
    native_count, native_failed, cases_failed = map(int, details[0])
    return count, failed, cases_failed, (native_count, native_failed) == (count, failed)


def run_native(labs, env, row, digest, output):
    lab, mode = row['lab'], row['mode']
    output.mkdir(parents=True)
    if digest is None:
        row['verdict'] = 'BUILD_FAIL'
        return
    binary = labs / 'build' / 'labs' / lab / lab
    # TSynTests uses the executable directory as its working directory.
    # Give each execution its own binary copy as well as an empty fixture cwd.
    fixture = Path(tempfile.mkdtemp(prefix=f'{mode}-', dir=labs / 'build'))
    executable = fixture / lab
    if sha256(binary) != digest or sha256(shutil.copy2(binary, executable)) != digest:
        row['verdict'] = 'HASH_MISMATCH'
        return
    row['binary_sha256'] = digest
    log_path, heap_path = output / 'test.log', output / 'heaptrc.log'
    run_env = dict(env, HEAPTRC=f'log={heap_path}', TMPDIR=str(fixture))
    args = [] if mode == 'ordinary' else [mode]
    started = time.monotonic()
    with log_path.open('wb') as log:
        result = subprocess.run(['timeout', '--kill-after=5', '180', executable, *args],
                                cwd=fixture, env=run_env, stdout=log, stderr=subprocess.STDOUT)
    row.update(exit=result.returncode, seconds=f'{time.monotonic() - started:.3f}')
    log = log_path.read_text(errors='replace')
    heap = heap_path.read_text(errors='replace') if heap_path.exists() else ''
    blocks = re.findall(r'^\s*(\d+)\s+unfreed memory blocks\b', heap, re.MULTILINE)
    observed, failed, cases, consistent = report_counts(log, lab in LEGACY_CONSOLE)
    ids = set(re.findall(r'^SQLITE_SOURCE_ID (.+)$', log, re.MULTILINE))
    versions = set(re.findall(r'^SQLITE_VERSION (.+)$', log, re.MULTILINE))
    sqlite_ok = ids == {SQLITE_SOURCE_ID} and versions == {SQLITE_VERSION}
    row.update(assertions=observed, failed=failed, cases_failed=cases,
               unfreed_blocks=blocks[0] if len(blocks) == 1 else None,
               sqlite='PASS' if sqlite_ok else ('FAIL' if lab == TRACKING_LAB or ids or versions
                                                else 'PREFLIGHT_ONLY'))
    if (result.returncode == 0 and blocks == ['0'] and consistent and
            observed == row['expected'] and failed == 0 and cases in (None, 0) and
            'All tests passed successfully.' in log and row['sqlite'] != 'FAIL' and
            sha256(executable) == digest and sha256(binary) == digest):
        row['verdict'] = 'PASS'
    else:
        row['verdict'] = 'FAIL'


def plan():
    for variant in VARIANTS:
        for lab, count in NATIVE.items():
            yield dict(variant=variant, group='native', lab=lab, mode='ordinary', expected=count)
        for mode, count in D_PROBES.items():
            yield dict(variant=variant, group='d', lab=TRACKING_LAB, mode=mode, expected=count)
        if variant == 'abc1d':
            for mode, count in C1_PROBES.items():
                yield dict(variant=variant, group='c1', lab=TRACKING_LAB, mode=mode, expected=count)


def execute(args, evidence, timings, results, outcome, provenance):
    env = dict(os.environ, FPC_BIN=FPC, LAB_BUILD_PROFILE='debug', LAB_MEMORY_MANAGER='rtl',
               LAB_SQLITE_MODE='dynamic', LAB_RESTMEMORY_C1='0', LC_ALL='C')
    if env.get('RESTMEMORY_SQLITE_LIB_DIR'):
        env['LD_LIBRARY_PATH'] = env['RESTMEMORY_SQLITE_LIB_DIR']
    candidate_root = args.candidate_directory.resolve(strict=True)
    preflight(candidate_root, env, provenance)
    check_processes()
    print('Exact framework revisions and toolchain verified', flush=True)
    if args.preflight_only:
        outcome['blocker'] = 'Preflight requested. No compilation or native execution attempted.'
        return 2
    require(args.host_idle_confirmed, 'Workstation idle status has not been confirmed')
    with (evidence.parent / 'parallel-build.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        check_processes()
        workspace = Path(tempfile.mkdtemp(prefix=f'{evidence.name}-work-', dir=ROOT / 'build'))
        provenance['labs_worktrees'] = str(workspace)
        isolate_labs(workspace, provenance['labs_revision'])
        outcome['status'] = 'FAIL'
        manifests = {}
        build_ok = True
        for variant, framework in provenance['framework'].items():
            check_processes()
            labs = workspace / f'labs-{variant}'
            elapsed, status, manifests[variant] = build_variant(labs, variant, framework, env, evidence)
            timings.writerow((variant, 'build', f'{elapsed:.3f}'))
            build_ok &= status == 0 and len(manifests[variant]) == len(NATIVE)

        for variant in VARIANTS:
            started = time.monotonic()
            for row in (item for item in plan() if item['variant'] == variant):
                check_processes()
                lab, group, mode = row['lab'], row['group'], row['mode']
                run_native(workspace / f'labs-{variant}', env, row, manifests[variant].get(lab),
                           evidence / variant / group / lab / mode)
                results.writerow(row)
                print(f"{variant} {group} {lab}/{mode}: {row['verdict']} "
                      f"({row.get('assertions')}/{row['expected']} assertions)", flush=True)
                outcome['passed'] += row['verdict'] == 'PASS'
            timings.writerow((variant, 'runtime', f'{time.monotonic() - started:.3f}'))
        confirmed = {}
        preflight(candidate_root, env, confirmed)
        for component in ('labs_revision', 'framework', 'fpc', 'sqlite'):
            require(provenance[component] == confirmed[component],
                    f'{component} changed during R7E')
    if not build_ok or outcome['passed'] != outcome['planned']:
        outcome['blocker'] = 'A build or native result failed verification. See the matrix and logs.'
        return 1
    outcome['status'] = 'PASS'
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('candidate_directory', type=Path, help='Parent of the two retained worktrees')
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--preflight-only', action='store_true')
    mode.add_argument('--host-idle-confirmed', action='store_true',
                      help='Operator has excluded overlapping workstation builds and benchmarks')
    args = parser.parse_args()
    os.umask(0o077)
    parent = ROOT / 'build' / 'evidence'
    parent.mkdir(parents=True, exist_ok=True)
    now = datetime.now().astimezone()
    evidence = Path(tempfile.mkdtemp(prefix=f'RESTMEMORY-01G-R7E-{now:%Y%m%d-%H%M%S}-', dir=parent))
    provenance = dict(started=now.isoformat(), platform=platform.platform(), build_jobs=JOBS,
                      runtime_jobs=1, profile='debug O1/g/gl/gh, RTL',
                      host_idle_confirmed=args.host_idle_confirmed)
    outcome = dict(status='NOT RUN', passed=0, planned=sum(1 for _ in plan()))
    fields = ['variant', 'group', 'lab', 'mode', 'expected', 'exit', 'assertions', 'failed',
              'cases_failed', 'unfreed_blocks', 'sqlite', 'binary_sha256', 'seconds', 'verdict']
    started = time.monotonic()
    status = 1
    try:
        for script in (Path(__file__), ROOT / 'scripts' / 'benchmark-build.py'):
            copy = Path(shutil.copy2(script, evidence))
            provenance.setdefault('orchestration_sha256', {})[copy.name] = sha256(copy)
        with (evidence / 'expected.tsv').open('w', newline='') as stream:
            expected = csv.DictWriter(stream, fieldnames=fields[:5], delimiter='\t')
            expected.writeheader()
            expected.writerows(plan())
        with (evidence / 'timing.tsv').open('w', newline='') as times, \
             (evidence / 'results.tsv').open('w', newline='') as rows:
            timings = csv.writer(times, delimiter='\t')
            timings.writerow(('variant', 'phase', 'wall_seconds'))
            results = csv.DictWriter(rows, fieldnames=fields, delimiter='\t')
            results.writeheader()
            status = execute(args, evidence, timings, results, outcome, provenance)
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, KeyboardInterrupt) as exc:
        outcome['blocker'] = str(exc) or type(exc).__name__
        print(outcome['blocker'], file=sys.stderr, flush=True)
    provenance['wall_seconds_before_archive'] = round(time.monotonic() - started, 3)
    save_json(evidence / 'provenance.json', provenance)
    save_json(evidence / 'outcome.json', outcome)
    (evidence / 'gate-exit.txt').write_text(f'{status}\n')
    archive = evidence.with_suffix('.tar.xz')
    with tarfile.open(archive, 'w:xz') as tar:
        tar.add(evidence, arcname=evidence.name)
    checksum = sha256(archive)
    archive.with_suffix('.xz.sha256').write_text(f'{checksum}  {archive.name}\n')
    print(f"R7E {outcome['status']}\nEvidence: {archive}\nSHA256: {checksum}", flush=True)
    return status


if __name__ == '__main__':
    sys.exit(main())
