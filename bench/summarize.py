#!/usr/bin/env python3
"""Turn bench.py CSV output into a Markdown table.

    python3 bench/summarize.py results/x.csv --baseline stock

Shows, per variant: runs, median total memory (PSS) with min-max, median
USS, processes, median page load, slow pages, and the change from the
baseline variant's median.
"""

import argparse
import csv
import statistics
from collections import OrderedDict


def med(xs):
    return statistics.median(xs) if xs else float("nan")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("csv")
    ap.add_argument("--baseline", default="stock")
    a = ap.parse_args()

    rows = list(csv.DictReader(open(a.csv)))
    by = OrderedDict()
    for r in rows:
        by.setdefault(r["variant"], []).append(r)
    if a.baseline not in by:
        raise SystemExit(f"no '{a.baseline}' rows in {a.csv}")

    def col(rs, k):
        return [float(r[k]) for r in rs if r[k] not in ("", None)]

    base_pss = med(col(by[a.baseline], "pss_mb"))
    base_load = med(col(by[a.baseline], "load_ms_median"))
    versions = sorted({r["firefox"] for r in rows})
    print(f"Firefox {', '.join(versions)}; {rows[0]['tabs']} tabs; "
          f"baseline: {a.baseline}\n")
    print("| Variant | Runs | Memory (PSS), median | Range | vs baseline | USS, median "
          "| Processes | Page load, median | vs baseline | Slow pages |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    for v, rs in by.items():
        pss = col(rs, "pss_mb")
        load = col(rs, "load_ms_median")
        d = (med(pss) - base_pss) / base_pss * 100
        dl = (med(load) - base_load) / base_load * 100
        print(f"| {v} | {len(rs)} | {med(pss):.0f} MB | {min(pss):.0f}-{max(pss):.0f} "
              f"| {'' if v == a.baseline else f'{d:+.1f}%'} | {med(col(rs, 'uss_mb')):.0f} MB "
              f"| {med(col(rs, 'processes')):.0f} | {med(load):.0f} ms "
              f"| {'' if v == a.baseline else f'{dl:+.1f}%'} "
              f"| {sum(int(r['load_failures']) for r in rs)} |")


if __name__ == "__main__":
    main()
