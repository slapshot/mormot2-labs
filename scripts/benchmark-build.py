#!/usr/bin/env python3
"""Build independent Pascal labs concurrently; compare wall times (Linux)."""
import argparse
import concurrent.futures as cf
import fcntl
import json
import os
from pathlib import Path
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--jobs', nargs='+', type=int, default=[1, 4, 8, 12])
    parser.add_argument('--repeat', type=int, default=1)
    parser.add_argument('--color', choices=['auto', 'always', 'never'], default='auto')
    parser.add_argument('--labs-root', type=Path, default=ROOT)
    parser.add_argument('--labs', nargs='+', help='Build only the named labs')
    parser.add_argument('--restmemory-c1', action='store_true',
                        help='Compile the experimental APIs into Lab 53E')
    args = parser.parse_args()
    if args.repeat < 1 or any(n < 1 for n in args.jobs) or len(set(args.jobs)) != len(args.jobs):
        parser.error('positive, distinct job counts and positive repeat required')
    color = args.color == 'always' or (args.color == 'auto' and sys.stdout.isatty() and 'NO_COLOR' not in os.environ)
    root = args.labs_root.resolve(strict=True)
    build = root / 'build' / 'labs'

    def say(message, code='36'):
        print(f'\033[{code}m{message}\033[0m' if color else message, flush=True)

    env = os.environ.copy()
    env.update(LAB_BUILD_PROFILE='debug', LAB_MEMORY_MANAGER='rtl')
    env.setdefault('LAB_SQLITE_MODE', 'dynamic')
    env['MORMOT_DIR'] = str(Path(env['MORMOT_DIR']).resolve(strict=True))
    compiler = shutil.which(env.get('FPC_BIN', 'fpc'))
    if not compiler:
        raise RuntimeError('FPC not found')
    env['FPC_BIN'] = str(Path(compiler).absolute())
    def git(directory, *args):
        return subprocess.check_output(['git', '-C', str(directory), *args], text=True).strip()
    revision = git(env['MORMOT_DIR'], 'rev-parse', 'HEAD')
    if git(env['MORMOT_DIR'], 'status', '--porcelain', '--untracked-files=no'):
        raise RuntimeError('Tracked mORMot2 changes: stop')
    env['LAB_MORMOT_SHA'] = revision
    available = {p.parent.name for p in (root / 'labs').glob('*/main.pas')}
    labs = args.labs or sorted(available)
    if not labs or not available.issuperset(labs) or len(set(labs)) != len(labs):
        parser.error('expected distinct, existing lab names')
    c1_lab = '53e-restmemory-tracking'
    if args.restmemory_c1 and c1_lab not in labs:
        parser.error('--restmemory-c1 requires Lab 53E')
    evidence = root / 'build' / 'evidence'
    evidence.mkdir(parents=True, exist_ok=True)
    with (evidence / 'parallel-build.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        run = Path(tempfile.mkdtemp(prefix='LAB-BUILD-TIMING-', dir=evidence))
        manifest = {
            'lab_revision': git(root, 'rev-parse', 'HEAD'),
            'lab_status': git(root, 'status', '--porcelain'),
            'mormot_revision': revision,
            'fpc': subprocess.check_output([env['FPC_BIN'], '-iV'], text=True).strip(),
            'sqlite_mode': env['LAB_SQLITE_MODE'], 'cpu_count': os.cpu_count(),
            'jobs': args.jobs, 'repeat': args.repeat, 'labs': labs, 'runs': [],
        }
        if args.restmemory_c1:
            manifest['restmemory_c1'] = c1_lab
        patch = subprocess.check_output(['git', '-C', str(root), 'diff', 'HEAD', '--binary'])
        (run / 'working-tree.patch').write_bytes(patch)
        def save():
            (run / 'results.json').write_text(json.dumps(manifest, indent=2) + '\n')
        save()
        say(f'Evidence: {run}')
        say(f'{len(labs)} labs; mORMot2 {revision}; SQLite {env["LAB_SQLITE_MODE"]}')
        for rep in range(1, args.repeat + 1):
            # Alternate order to reduce systematic warm-cache bias across repetitions.
            for jobs in (args.jobs if rep % 2 else list(reversed(args.jobs))):
                phase = run / f'r{rep}-j{jobs}'
                phase.mkdir()
                if git(env['MORMOT_DIR'], 'rev-parse', 'HEAD') != revision or git(env['MORMOT_DIR'], 'status', '--porcelain', '--untracked-files=no'):
                    raise RuntimeError('mORMot2 changed during measurement')
                for lab in labs:
                    out = build / lab
                    units = out / 'units'
                    if units.exists():
                        shutil.rmtree(units)
                    (out / lab).unlink(missing_ok=True)
                say(f'===== REP {rep} / JOBS {jobs} =====')
                def build_one(lab):
                    started = time.perf_counter()
                    log = phase / f'{lab}.log'
                    build_env = env
                    if args.restmemory_c1 and lab == c1_lab:
                        build_env = dict(env, LAB_RESTMEMORY_C1='1')
                    with log.open('wb') as stream, tempfile.TemporaryDirectory(prefix='work-', dir=phase) as cwd:
                        result = subprocess.run(['bash', str(root / 'scripts' / 'build-labs.sh'), lab], cwd=cwd, env=build_env, stdout=stream, stderr=subprocess.STDOUT)
                    ok = result.returncode == 0 and os.access(build / lab / lab, os.X_OK)
                    return {'lab': lab, 'seconds': time.perf_counter() - started, 'exit_code': result.returncode, 'ok': ok, 'log': str(log.relative_to(run))}
                start = time.perf_counter()
                results = []
                with cf.ThreadPoolExecutor(max_workers=jobs) as pool:
                    futures = [pool.submit(build_one, lab) for lab in labs]
                    for future in cf.as_completed(futures):
                        item = future.result()
                        results.append(item)
                        say(f'{"PASS" if item["ok"] else "FAIL"} {item["lab"]}: {item["seconds"]:.2f} s', '32' if item['ok'] else '31')
                elapsed = time.perf_counter() - start
                ok = all(item['ok'] for item in results)
                manifest['runs'].append({'repeat': rep, 'jobs': jobs, 'seconds': elapsed, 'ok': ok, 'results': sorted(results, key=lambda x: x['lab'])})
                save()
                say(f'{"PASS" if ok else "FAIL"} jobs={jobs}: {elapsed:.2f} s', '32' if ok else '31')
                if not ok:
                    for item in results:
                        if not item['ok']:
                            print(f'--- {item["log"]} ---', flush=True)
                            print('\n'.join((run / item['log']).read_text(errors='replace').splitlines()[-25:]), flush=True)
                    return 1
        medians = {n: statistics.median(r['seconds'] for r in manifest['runs'] if r['jobs'] == n) for n in args.jobs}
        baseline = medians.get(1)
        say('===== BUILD TIMING SUMMARY (median wall seconds) =====')
        print('Jobs       Seconds      Speedup', flush=True)
        for n, elapsed in medians.items():
            speedup = f'{baseline / elapsed:.2f}x' if baseline is not None else 'n/a'
            print(f'{n:4d} {elapsed:13.2f} {speedup:>12}', flush=True)
        manifest['medians_seconds'] = medians
        save()
        say(f'BUILD MATRIX PASS: {run}', '32')
        return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, KeyError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f'ERROR: {exc}', file=sys.stderr)
        sys.exit(1)
