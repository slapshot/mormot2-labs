#!/usr/bin/env python3
"""C5-04 frozen design, exact log checks and paired engineering decisions."""
import csv
import hashlib
import importlib.util
import itertools
import math
from pathlib import Path
import re
import statistics
import sys

VARIANTS = ('baseline', 'legacy', 'bounded', 'disabled', 'indexed')
SIZES = (10_000, 100_000, 1_000_000)
BLOCKS = 40
RANK = 32
N_METRICS = 68
ENDPOINTS = len(SIZES) * 2 * N_METRICS
FIXED = ('idle100_us', 'fixed_mutation_us', 'fixed_flush_us', 'mixed_update_us',
         'mixed_add_us', 'mixed_delete_us', 'mixed_flush_us', 'mixed_total_us',
         'seed_add_us', 'seed_flush_us', 'seed_total_us')
HEADER = ('rows', 'rep', 'warmup', 'seed', 'slot', 'order')


def schedule():
    # Balanced five-treatment Williams sequences with their reversals.
    # Deterministic shuffle inside each ten-block cycle, independent of timings.
    orders = []
    for shift in range(5):
        seq = [VARIANTS[(x + shift) % 5] for x in (0, 1, 4, 2, 3)]
        orders.extend((' '.join(seq), ' '.join(reversed(seq))))
    for group, n in enumerate(SIZES):
        for rep in range(BLOCKS + 1):
            cycle, index = divmod(max(0, rep - 1), 10)
            def key(x):
                return hashlib.sha256(f'C504/{n}/{cycle}/{x}'.encode()).digest()
            order = sorted(orders, key=key)[index] if rep else orders[-1]
            # Non-overlapping initial 32-bit LCG states across all scenarios.
            seed = 450000 + 4096 * group + 32 * rep
            slot = ((rep - 1) * 7 + group) % 18 if rep else 0
            yield (n, rep, int(rep == 0), seed, slot, order)


def budget(n, candidate, workload, metric):
    """Return max percentage of reference and additive allowance (us or KiB)."""
    if metric == 'peak_rss_kib':
        return 105, 512
    if candidate == 'disabled':
        return 105, 5
    if metric == 'idle100_us':
        return 10, 0
    if metric == 'fixed_flush_us':
        return {10_000: 85, 100_000: 50, 1_000_000: 10}[n], 0
    if metric == 'fixed_combined_us':
        return {10_000: 95, 100_000: 65, 1_000_000: 20}[n], 0
    if metric == 'mixed_total_us':
        return (95 if n == 10_000 else 75), 0
    if metric in ('mutation_us', 'fixed_mutation_us', 'mixed_update_us', 'mixed_add_us'):
        return 120, 100
    if metric in ('flush_us', 'combined_us'):
        density = int(workload.split('/')[1])
        if density in (1, 10):
            # Two objectives per density at each distribution.
            targets = {1: (80, 90), 10: (90, 95)} if n == 10_000 else {1: (40, 60), 10: (75, 85)}
            return targets[density][int(metric == 'combined_us')], 0
    return 105, 5


def read_log(folder, kind, a):
    lines = (folder / kind / 'test.log').read_text().splitlines()
    assert lines.count('SQLITE_SOURCE_ID ' + a.SQLID) == 1, folder
    marker = 'REALISTIC_ORACLE PASS scenarios=18' if kind == 'realistic' else 'C5_FIXED_ORACLE PASS'
    assert lines.count(marker) == 1, folder
    assert not any(line.startswith(('FAIL ', 'STOP:')) for line in lines), folder
    pattern = kind.upper() + r'_MEMORY VmHWM:\s+(\d+)\s+kB'
    rss = [int(m[1]) for line in lines if (m := re.fullmatch(pattern, line))]
    assert len(rss) == 1 and rss[0] > 0, (folder, kind, rss)
    def entries(prefix):
        return [a.fields(line) for line in lines if line.startswith(prefix + ' ')]
    return entries('C5_STATE'), entries('REALISTIC_BENCH' if kind == 'realistic' else 'C5_FIXED_BENCH'), rss[0]


def check_state(state, phase, enabled, pending=0, scan=False):
    expected = dict(phase=phase, enabled=str(int(enabled)),
                    pending=str(pending if enabled else 0), scan=str(int(enabled and scan)))
    assert state == expected, (state, expected)


def sample(root, a, n, rep, seed, slot, variant, expected, states):
    enabled = variant not in ('baseline', 'disabled')
    folder = root / 'bench' / str(n) / str(rep) / variant
    limit = max(64, n // 8) if variant == 'legacy' else min(16384, max(64, n // 20))
    values = {}
    mode, rows, rss = read_log(folder, 'realistic', a)
    assert len(rows) == 18 and len(mode) == 36, folder
    values['realistic', 'peak_rss_kib'] = rss
    for step, row in enumerate(rows):
        scenario = (step + slot) % 18
        k, digest, _ = expected[scenario]
        pattern, d = a.PATTERNS[scenario // 6], a.DENSITY[scenario % 6]
        assert tuple(int(row[x]) for x in ('rows', 'seed', 'slot', 'step', 'density_permille',
                                          'dirty', 'digest')) == (n, seed, slot, step, d, k, digest), folder
        assert row['pattern'] == pattern
        before, after = mode[2*step:2*step+2]
        check_state(before, 'realistic-before', enabled, min(k, limit), k > limit)
        check_state(after, 'realistic-after', enabled)
        workload = f'{pattern}/{d}'
        for state in (before, after):
            states.append(dict(rows=n, rep=rep, variant=variant, workload=workload, **state))
        mutation, flush = int(row['mutation_us']), int(row['flush_us'])
        values[workload, 'mutation_us'] = mutation
        values[workload, 'flush_us'] = flush
        values[workload, 'combined_us'] = mutation + flush
    mode, rows, rss = read_log(folder, 'fixed', a)
    assert len(rows) == 1 and len(mode) == 4, folder
    values['fixed', 'peak_rss_kib'] = rss
    for state, phase in zip(mode, ('idle-before', 'fixed-before', 'fixed-after', 'mixed-after')):
        check_state(state, phase, enabled, 100 if phase == 'fixed-before' else 0)
        states.append(dict(rows=n, rep=rep, variant=variant, workload='fixed', **state))
    row = rows[0]
    assert (int(row['rows']), int(row['fixed_dirty']), int(row['churn'])) == (n, 100, 16)
    for metric in FIXED:
        values['fixed', metric] = int(row[metric])
    values['fixed', 'fixed_combined_us'] = int(row['fixed_mutation_us']) + int(row['fixed_flush_us'])
    for name, parts in (('mixed', ('update', 'add', 'delete', 'flush')), ('seed', ('add', 'flush'))):
        assert int(row[name + '_total_us']) >= sum(int(row[f'{name}_{x}_us']) for x in parts), folder
    assert len(values) == N_METRICS and min(values.values()) > 0, (folder, 'missing or zero measurement')
    return values


def evaluate(n, v, workload, metric, pairs):
    assert len(pairs) == BLOCKS
    percent, allowance = budget(n, v, workload, metric)
    margins = [100*y - percent*x - 100*allowance for x, y in pairs]
    upper = sorted(margins)[RANK - 1] / 100
    halves = [statistics.median(margins[i:i+BLOCKS//2])/100 for i in (0, BLOCKS//2)]
    verdict = 'PASS' if upper < 0 and max(halves) < 0 else 'NOT_QUALIFIED'
    return dict(rows=n, variant=v, workload=workload, metric=metric, max_pct_of_base=percent,
                allowance=allowance, pairs=BLOCKS, strictly_below=sum(x < 0 for x in margins),
                upper_margin=upper, first_half=halves[0], second_half=halves[1], verdict=verdict)


def summarize(n, workload, metric, base, v, pairs, deltas, a):
    ratios = []
    for rep, (x, y) in enumerate(pairs, 1):
        diff = 100 * (y/x - 1)
        ratios.append(diff)
        deltas.append(dict(rows=n, rep=rep, workload=workload, metric=metric, base=base, variant=v,
                           reference=x, measured=y, delta_pct=diff))
    return dict(rows=n, workload=workload, metric=metric, base=base, variant=v, pairs=len(pairs),
                reference_median=statistics.median(x for x, _ in pairs),
                measured_median=statistics.median(y for _, y in pairs),
                median_pct=statistics.median(ratios), q1_pct=a.quantile(ratios, .25),
                q3_pct=a.quantile(ratios, .75), best_pct=min(ratios), worst_pct=max(ratios),
                faster=sum(x < 0 for x in ratios))


def analyze(root):
    spec = importlib.util.spec_from_file_location('selection', root / 'selection.py')
    a = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(a)
    design = list(schedule())
    with (root / 'execution-order.tsv').open(newline='') as f:
        rows = list(csv.reader(f, delimiter='\t'))
    assert rows == [list(HEADER)] + [[str(x) for x in b] for b in design], 'incomplete or altered plan'
    measurements, states, deltas, summary, checks = [], [], [], [], []
    for n in SIZES:
        matrix = {}
        for size, rep, warmup, seed, slot, order in design:
            if size != n:
                continue
            expected = [a.selection(n, seed, scenario) for scenario in range(18)]
            for v in order.split():
                g = sample(root, a, n, rep, seed, slot, v, expected, states)
                if warmup:
                    continue
                matrix[rep, v] = g
                for (workload, metric), value in g.items():
                    measurements.append(dict(rows=n, rep=rep, variant=v, workload=workload,
                                             metric=metric, value=value))
        assert len(matrix) == BLOCKS * len(VARIANTS)
        for key in sorted(matrix[1, 'baseline']):
            workload, metric = key
            for base, v in itertools.combinations(VARIANTS, 2):
                pairs = [(matrix[r, base][key], matrix[r, v][key]) for r in range(1, BLOCKS+1)]
                summary.append(summarize(n, workload, metric, base, v, pairs, deltas, a))
                if base == 'baseline' and v in ('disabled', 'indexed'):
                    checks.append(evaluate(n, v, workload, metric, pairs))
    assert len(checks) == ENDPOINTS == 408
    assert len(measurements) == 40800 and len(deltas) == 81600
    assert len(summary) == 2040 and len(states) == 24600
    tail = sum(math.comb(BLOCKS, x) for x in range(RANK, BLOCKS+1))/2**BLOCKS
    assert tail * ENDPOINTS < .05
    for name, data in [('observations', measurements), ('paired-deltas', deltas), ('summary', summary),
                       ('index-states', states), ('acceptance', checks)]:
        a.tsv(root / (name + '.tsv'), data)
    failed = [c for c in checks if c['verdict'] != 'PASS']
    print('C504 checks', len(checks), 'outside', len(failed), 'sign_bound', tail * ENDPOINTS)
    for row in failed:
        print('NOT_QUALIFIED', row)
    if failed:
        return 3
    print('C504 PREDECLARED ENGINEERING BUDGETS PASS')
    return 0


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('Validation requires Python assertions')
    if len(sys.argv) != 2:
        raise SystemExit('Expected --plan or the evidence directory')
    if sys.argv[1] == '--plan':
        writer = csv.writer(sys.stdout, delimiter='\t', lineterminator='\n')
        writer.writerow(HEADER)
        writer.writerows(schedule())
    else:
        sys.exit(analyze(Path(sys.argv[1])))
