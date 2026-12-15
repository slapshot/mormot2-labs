#!/usr/bin/env python3
"""Validate and summarize the six-way RESTMEMORY paired campaign."""
from __future__ import annotations

import csv
import re
import statistics
import sys
from pathlib import Path

VARIANTS = ("official", "c1", "c2", "c3", "c4_01", "c4_02b")
SIZES = (1000, 10000, 100000)
METRICS = (
    "insert_us", "sparse_head_us", "dense_us", "first_dirty_us",
    "middle_dirty_us", "last_dirty_us", "sparse_tail_us", "idle100_us",
    "peak_rss_kib",
)
POSITION_ORDERS = (
    "single-first,single-middle,single-last",
    "single-first,single-last,single-middle",
    "single-middle,single-first,single-last",
    "single-middle,single-last,single-first",
    "single-last,single-first,single-middle",
    "single-last,single-middle,single-first",
)
ORDER_SCHEDULE = (
    ("official", "c1", "c2", "c3", "c4_01", "c4_02b"),
    ("c1", "c2", "c3", "c4_01", "c4_02b", "official"),
    ("c2", "c3", "c4_01", "c4_02b", "official", "c1"),
    ("c3", "c4_01", "c4_02b", "official", "c1", "c2"),
    ("c4_01", "c4_02b", "official", "c1", "c2", "c3"),
    ("c4_02b", "official", "c1", "c2", "c3", "c4_01"),
    ("c4_02b", "c4_01", "c3", "c2", "c1", "official"),
    ("c4_01", "c3", "c2", "c1", "official", "c4_02b"),
    ("c3", "c2", "c1", "official", "c4_02b", "c4_01"),
    ("c2", "c1", "official", "c4_02b", "c4_01", "c3"),
    ("c1", "official", "c4_02b", "c4_01", "c3", "c2"),
    ("official", "c4_02b", "c4_01", "c3", "c2", "c1"),
)
ADJACENT = (
    ("official", "c1"), ("c1", "c2"), ("c2", "c3"),
    ("c3", "c4_01"), ("c4_01", "c4_02b"),
)

def one(pattern: re.Pattern[str], text: str, where: str) -> tuple[str, ...]:
    found = list(pattern.finditer(text))
    if len(found) != 1:
        raise SystemExit(f"{where}: expected one match for {pattern.pattern!r}, got {len(found)}")
    return found[0].groups()

def quartiles(values: list[float]) -> tuple[float, float]:
    q = statistics.quantiles(values, n=4, method="inclusive")
    return q[0], q[2]

def pair_stats(base: list[int], candidate: list[int]):
    changes = [100.0 * (b2 / b1 - 1.0) for b1, b2 in zip(base, candidate)]
    q1, q3 = quartiles(changes)
    return (statistics.median(changes), q1, q3,
            sum(x < 0 for x in changes), sum(x > 0 for x in changes),
            sum(x == 0 for x in changes))

def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: summarize-restmemory-c4-03-unified.py EVIDENCE_DIR SQLITE_SOURCE_ID")
    root, sqlid = Path(sys.argv[1]), sys.argv[2]
    base_re = re.compile(
        r"^FLUSH_BENCH rows=(\d+) sparse_rows=(\d+) insert_us=(\d+) sparse_us=(\d+) dense_us=(\d+)"
        r" idle100_us=(\d+)$", re.M)
    pos_re = re.compile(
        r"^FLUSH_POSITION_BENCH rows=(\d+) first_dirty_us=(\d+) middle_dirty_us=(\d+)"
        r" last_dirty_us=(\d+) sparse_tail_us=(\d+)$", re.M)
    order_re = re.compile(
        r"^FLUSH_ORDER order=(\d+) positions=([^ ]+) sparse=(head-tail|tail-head)$", re.M)
    hwm_re = re.compile(r"^BENCH_MEMORY after_idle VmHWM:\s+(\d+)\s+kB$", re.M)

    with (root / "execution-order.tsv").open(newline="") as f:
        execution_rows = list(csv.DictReader(f, delimiter="\t"))
    if len(execution_rows) != 450:
        raise SystemExit(f"expected 450 execution-order rows, got {len(execution_rows)}")
    execution_map: dict[tuple[int, int], list[str]] = {}
    for row in execution_rows:
        n, rep = int(row["rows"]), int(row["repetition"])
        key = (n, rep)
        execution_map.setdefault(key, []).append(row["variant"])
        expected_position = 0 if rep == 0 else ((rep - 1 + ((rep - 1) // 12) * 2) % 6)
        expected_schedule = "warmup" if rep == 0 else str((rep - 1) % 12)
        expected_order = VARIANTS if rep == 0 else ORDER_SCHEDULE[(rep - 1) % 12]
        if int(row["position_order"]) != expected_position:
            raise SystemExit(f"position-order schedule mismatch at rows={n}, rep={rep}")
        if row["schedule_index"] != expected_schedule:
            raise SystemExit(f"variant schedule index mismatch at rows={n}, rep={rep}")
        if tuple(row["variant_order"].split()) != expected_order:
            raise SystemExit(f"variant-order label mismatch at rows={n}, rep={rep}")
    for n in SIZES:
        for rep in range(25):
            actual = tuple(execution_map.get((n, rep), ()))
            expected = VARIANTS if rep == 0 else ORDER_SCHEDULE[(rep - 1) % 12]
            if actual != expected:
                raise SystemExit(f"execution order mismatch at rows={n}, rep={rep}: {actual} != {expected}")

    data: dict[tuple[int, str, int], dict[str, int]] = {}
    with (root / "samples.tsv").open("w", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(("variant", "rows", "repetition", "position_order", "schedule_index",
                    "sparse_rows", *METRICS))
        for n in SIZES:
            for rep in range(25):
                pos_order = 0 if rep == 0 else ((rep - 1 + ((rep - 1) // 12) * 2) % 6)
                schedule = "warmup" if rep == 0 else str((rep - 1) % 12)
                for variant in VARIANTS:
                    log = (root / "bench" / variant / str(n) / str(rep) / "test.log").read_text(
                        errors="replace")
                    if log.count(f"SQLITE_SOURCE_ID {sqlid}") != 1:
                        raise SystemExit(f"{variant}/{n}/{rep}: SQLite source ID mismatch")
                    base = one(base_re, log, f"{variant}/{n}/{rep}")
                    pos = one(pos_re, log, f"{variant}/{n}/{rep}")
                    order = one(order_re, log, f"{variant}/{n}/{rep}")
                    hwm = one(hwm_re, log, f"{variant}/{n}/{rep}")
                    rows, sparse, insert, sparse_head, dense, idle = map(int, base)
                    pos_rows, first, middle, last, sparse_tail = map(int, pos)
                    actual_order, positions, sparse_order = order
                    if rows != n or pos_rows != n or sparse != n // 100:
                        raise SystemExit(f"{variant}/{n}/{rep}: row-count mismatch")
                    if int(actual_order) != pos_order or positions != POSITION_ORDERS[pos_order]:
                        raise SystemExit(f"{variant}/{n}/{rep}: position order mismatch")
                    expected_sparse = "head-tail" if pos_order % 2 == 0 else "tail-head"
                    if sparse_order != expected_sparse:
                        raise SystemExit(f"{variant}/{n}/{rep}: sparse order mismatch")
                    values = {
                        "insert_us": insert, "sparse_head_us": sparse_head, "dense_us": dense,
                        "first_dirty_us": first, "middle_dirty_us": middle,
                        "last_dirty_us": last, "sparse_tail_us": sparse_tail,
                        "idle100_us": idle, "peak_rss_kib": int(hwm[0]),
                    }
                    if min(values.values()) <= 0:
                        raise SystemExit(f"{variant}/{n}/{rep}: non-positive measurement")
                    data[(n, variant, rep)] = values
                    w.writerow((variant, n, rep, pos_order, schedule, sparse,
                                *(values[m] for m in METRICS)))

    with (root / "absolute-medians.tsv").open("w", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(("rows", "metric", "variant", "median", "unit"))
        for n in SIZES:
            for metric in METRICS:
                unit = "KiB" if metric == "peak_rss_kib" else "us"
                for variant in VARIANTS:
                    vals = [data[(n, variant, rep)][metric] for rep in range(1, 25)]
                    w.writerow((n, metric, variant, f"{statistics.median(vals):.2f}", unit))

    all_pairs = [(VARIANTS[i], VARIANTS[j])
                 for i in range(len(VARIANTS)) for j in range(i + 1, len(VARIANTS))]
    with (root / "pairwise.tsv").open("w", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(("rows", "metric", "baseline", "candidate", "baseline_median",
                    "candidate_median", "paired_median_change_pct", "paired_q1_pct",
                    "paired_q3_pct", "faster_pairs", "slower_pairs", "equal_pairs"))
        for n in SIZES:
            for metric in METRICS:
                for baseline, candidate in all_pairs:
                    a = [data[(n, baseline, rep)][metric] for rep in range(1, 25)]
                    b = [data[(n, candidate, rep)][metric] for rep in range(1, 25)]
                    med, q1, q3, faster, slower, equal = pair_stats(a, b)
                    w.writerow((n, metric, baseline, candidate,
                                f"{statistics.median(a):.2f}", f"{statistics.median(b):.2f}",
                                f"{med:.3f}", f"{q1:.3f}", f"{q3:.3f}",
                                faster, slower, equal))

    for filename, pairs in (
        ("paired-vs-official.tsv", tuple(("official", v) for v in VARIANTS[1:])),
        ("paired-adjacent.tsv", ADJACENT),
    ):
        with (root / filename).open("w", newline="") as f:
            w = csv.writer(f, delimiter="\t", lineterminator="\n")
            w.writerow(("rows", "metric", "baseline", "candidate", "paired_median_change_pct",
                        "paired_q1_pct", "paired_q3_pct", "faster_pairs", "slower_pairs", "equal_pairs"))
            for n in SIZES:
                for metric in METRICS:
                    for baseline, candidate in pairs:
                        a = [data[(n, baseline, rep)][metric] for rep in range(1, 25)]
                        b = [data[(n, candidate, rep)][metric] for rep in range(1, 25)]
                        med, q1, q3, faster, slower, equal = pair_stats(a, b)
                        w.writerow((n, metric, baseline, candidate, f"{med:.3f}",
                                    f"{q1:.3f}", f"{q3:.3f}", faster, slower, equal))

    print("SIX-WAY RESTMEMORY SUMMARY PASS")
    print("450 processes validated; 24 matched six-variant blocks per size; warmups excluded.")
    print("Generated samples.tsv, absolute-medians.tsv, pairwise.tsv,")
    print("paired-vs-official.tsv and paired-adjacent.tsv.")
    print("Negative paired changes mean faster/lower cost.")
    print("===== PAIRED CHANGES VS OFFICIAL AT 100K =====")
    with (root / "paired-vs-official.tsv").open(newline="") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            if row["rows"] == "100000":
                print("\t".join(row[k] for k in (
                    "metric", "candidate", "paired_median_change_pct",
                    "paired_q1_pct", "paired_q3_pct", "faster_pairs", "slower_pairs")))
    print("===== ADJACENT VARIANT CHANGES AT 100K =====")
    with (root / "paired-adjacent.tsv").open(newline="") as f:
        for row in csv.DictReader(f, delimiter="\t"):
            if row["rows"] == "100000":
                print("\t".join(row[k] for k in (
                    "metric", "baseline", "candidate", "paired_median_change_pct",
                    "paired_q1_pct", "paired_q3_pct", "faster_pairs", "slower_pairs")))

if __name__ == "__main__":
    main()
