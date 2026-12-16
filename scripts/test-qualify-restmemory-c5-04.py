"""Offline reporting regression. Synthetic input only. Never invoke a Pascal binary."""
from collections import Counter
import csv
import importlib.util
import itertools
from pathlib import Path
import shutil
import tempfile


def module(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


HERE = Path(__file__).resolve().parent
q = module(HERE / 'qualify-restmemory-c5-04.py')
a = module(HERE / 'selection-restmemory-c5-02.py')


def check_plan():
    for n in q.SIZES:
        group = [r for r in q.schedule() if r[0] == n and not r[2]]
        assert len(group) == 40
        orders = [r[-1].split() for r in group]
        for position in zip(*orders):
            assert set(Counter(position).values()) == {8}
        adjacent = Counter(pair for order in orders for pair in zip(order, order[1:]))
        assert set(adjacent) == set(itertools.permutations(q.VARIANTS, 2))
        assert set(adjacent.values()) == {8}
        assert set(Counter(b[4] for b in group).values()) == {2, 3}
    assert len({seed*16+s+1 for _, _, _, seed, _, _ in q.schedule()
                for s in range(18)}) == 123*18
    for good in (31, 32):
        pairs = [(100, 1 if i < good else 110) for i in range(40)]
        row = q.evaluate(10000, 'disabled', 'fixed', 'seed_total_us', pairs)
        assert (row['verdict'] == 'PASS') == (good == 32)
    # A boundary tie must fail, even though its relative increase looks small.
    assert q.evaluate(10000, 'disabled', 'fixed', 'seed_total_us',
                      [(100, 110)] * 40)['verdict'] == 'NOT_QUALIFIED'


def generate(root):
    shutil.copyfile(HERE / 'selection-restmemory-c5-02.py', root / 'selection.py')
    with (root / 'execution-order.tsv').open('w', newline='') as f:
        writer = csv.writer(f, delimiter='\t')
        writer.writerow(q.HEADER)
        writer.writerows(q.schedule())
    for n, rep, warmup, seed, slot, order in q.schedule():
        expected = [a.selection(n, seed, scenario) for scenario in range(18)]
        for v in order.split():
            folder = root / 'bench' / str(n) / str(rep) / v
            on = int(v in ('indexed', 'bounded', 'legacy'))
            limit = max(n//8, 64) if v == 'legacy' else min(16384, max(n//20, 64))
            def mark(phase, k=0):
                return (f'C5_STATE phase={phase} enabled={on} pending={min(k,limit)*on}'
                        f' scan={int(k>limit)*on}')
            for kind in ('realistic', 'fixed'):
                out = folder / kind
                out.mkdir(parents=True)
                lines = ['SQLITE_SOURCE_ID ' + a.SQLID, f'{kind.upper()}_MEMORY VmHWM: 20000 kB']
                if kind == 'realistic':
                    for step in range(18):
                        s = (step+slot) % 18
                        k, digest, _ = expected[s]
                        lines.extend([mark('realistic-before', k), mark('realistic-after'),
                                      f'REALISTIC_BENCH rows={n} seed={seed} slot={slot} step={step} '
                                      f'pattern={a.PATTERNS[s//6]} density_permille={a.DENSITY[s%6]} '
                                      f'dirty={k} digest={digest} mutation_us=100 flush_us={100 if on else 10000}'])
                    lines.append('REALISTIC_ORACLE PASS scenarios=18')
                else:
                    lines.extend([mark('idle-before'), mark('fixed-before', 100),
                                  mark('fixed-after'), mark('mixed-after'),
                                  f'C5_FIXED_BENCH rows={n} fixed_dirty=100 churn=16 '
                                  f'idle100_us={10 if on else 10000} fixed_mutation_us=100 '
                                  f'fixed_flush_us={100 if on else 10000} seed_add_us=1000 '
                                  'seed_flush_us=10000 seed_total_us=11005 mixed_add_us=50 '
                                  'mixed_delete_us=200 mixed_update_us=100 '
                                  f'mixed_flush_us={100 if on else 10000} mixed_total_us={460 if on else 10360}',
                                  'C5_FIXED_ORACLE PASS'])
                (out / 'test.log').write_text('\n'.join(lines)+'\n')


def negative_tests(root):
    p = root / 'bench/10000/1/indexed/realistic/test.log'
    data = p.read_text()
    expected = [a.selection(10000, 450032, s) for s in range(18)]
    for old, new in [('pending=10 ', 'pending=9 '), ('enabled=1', 'enabled=0'),
                     ('PASS scenarios=18', 'FAIL'), ('flush_us=100', 'flush_us=0'),
                     ('digest=', 'digest=9')]:
        changed = data.replace(old, new, 1)
        assert changed != data
        p.write_text(changed)
        try:
            q.sample(root, a, 10000, 1, 450032, 0, 'indexed', expected, [])
        except AssertionError:
            continue
        raise AssertionError('Corrupt log accepted: '+old)
    p.write_text(data)


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('Python assertions required')
    check_plan()
    with tempfile.TemporaryDirectory(prefix='synthetic-c504-') as name:
        root = Path(name)
        generate(root)
        negative_tests(root)
        assert q.analyze(root) == 0
        reports = {p: p.read_bytes() for p in root.glob('*.tsv') if p.name != 'execution-order.tsv'}
        assert len(reports) == 5
        assert q.analyze(root) == 0
        assert all(p.read_bytes() == data for p, data in reports.items())
    print('SYNTHETIC ONLY: design, five corrupted-log controls and exact replay passed')
