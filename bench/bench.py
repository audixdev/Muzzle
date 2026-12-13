#!/usr/bin/env python3
"""Measure Firefox memory with and without Muzzle.

Each run starts Firefox on a fresh profile, opens one tab per line of
sites.txt (two pages per tab), goes back to the first tab, waits, and then
samples memory for the whole process tree. Variants are run in turn
(A, B, C, A, B, C, ...) so slow drift in the network or the machine hits
them all alike.

Variants:
  stock         no user.js (only the harness prefs every run gets)
  muzzle        the repo's user.js
  muzzle+NAME   user.js plus candidate NAME from candidates.json

    python3 bench/bench.py --firefox FF --runs 5 --out results/x.csv \
        stock muzzle

Writes one CSV row per run. summarize.py turns the CSV into tables.
"""

import argparse
import csv
import json
import os
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import ffdriver  # noqa: E402

FIELDS = [
    "variant", "round", "firefox", "tabs", "startup_ms", "load_ms_median",
    "load_failures", "pss_mb", "uss_mb", "processes", "write_mb",
]

LOAD_TIME = """
const e = performance.getEntriesByType("navigation")[0];
return e ? Math.round(e.loadEventEnd || e.duration) : null;
"""


def read_sites(path):
    out = []
    for line in open(path):
        line = line.strip()
        if line and not line.startswith("#"):
            out.append(line.split())
    return out


def memory(pids):
    """Total PSS and USS in MB, and the number of live processes."""
    pss = uss = n = 0
    for pid in pids:
        try:
            with open(f"/proc/{pid}/smaps_rollup") as f:
                for line in f:
                    k, v = line.split(":", 1)
                    if k == "Pss":
                        pss += int(v.split()[0])
                    elif k in ("Private_Clean", "Private_Dirty"):
                        uss += int(v.split()[0])
            n += 1
        except (OSError, ValueError):
            pass
    return pss / 1024, uss / 1024, n


def written(pids):
    """Bytes the processes have written to storage so far, in MB."""
    total = 0
    for pid in pids:
        try:
            for line in open(f"/proc/{pid}/io"):
                if line.startswith("write_bytes:"):
                    total += int(line.split()[1])
        except OSError:
            pass
    return total / 1024 / 1024


def variant_profile(name, candidates):
    if name == "stock":
        return ffdriver.make_profile(None)
    if name == "muzzle":
        return ffdriver.make_profile(os.path.join(ROOT, "user.js"))
    if name.startswith("muzzle+"):
        extra = candidates[name.split("+", 1)[1]]
        return ffdriver.make_profile(os.path.join(ROOT, "user.js"), extra)
    raise SystemExit(f"unknown variant {name}")


def one_run(args, variant, rnd, sites, candidates):
    prof = variant_profile(variant, candidates)
    t0 = time.monotonic()
    ff = ffdriver.Firefox(args.firefox, prof, headless=args.headless)
    startup_ms = (time.monotonic() - t0) * 1000
    try:
        version = ff.js("return Services.appinfo.version;", chrome=True)
        # Let startup work (New Tab, remote settings) finish first.
        time.sleep(args.warmup)
        first = ff.handles()[0]
        loads, failures = [], 0
        for i, urls in enumerate(sites):
            if i > 0:
                ff.new_tab()
            for url in urls:
                try:
                    ff.navigate(url, timeout_ms=int(args.page_timeout * 1000))
                    t = ff.js(LOAD_TIME)
                    if t:
                        loads.append(t)
                except ffdriver.MarionetteError:
                    # Usually a page that's still loading at the timeout. It
                    # keeps loading in its tab; we just move on.
                    failures += 1
        ff.switch(first)
        # Bring the first tab to the front, so the others are background
        # tabs like in normal use.
        ff.js("gBrowser.selectedTab = gBrowser.tabs[0];", chrome=True)
        pids = ff.pids()
        w0 = written(pids)
        time.sleep(args.settle)
        samples = []
        for _ in range(args.samples):
            samples.append(memory(ff.pids()))
            time.sleep(args.sample_gap)
        w1 = written(ff.pids())
        pss = statistics.mean(s[0] for s in samples)
        uss = statistics.mean(s[1] for s in samples)
        procs = max(s[2] for s in samples)
        return {
            "variant": variant, "round": rnd, "firefox": version,
            "tabs": len(sites), "startup_ms": round(startup_ms),
            "load_ms_median": round(statistics.median(loads)) if loads else "",
            "load_failures": failures, "pss_mb": round(pss, 1),
            "uss_mb": round(uss, 1), "processes": procs,
            "write_mb": round(max(w1 - w0, 0), 2),
        }
    finally:
        ff.quit()
        ffdriver.remove_profile(prof)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("variants", nargs="+")
    ap.add_argument("--firefox", required=True)
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--sites", default=os.path.join(HERE, "sites.txt"))
    ap.add_argument("--warmup", type=float, default=5,
                    help="seconds to wait after startup")
    ap.add_argument("--page-timeout", type=float, default=15,
                    help="seconds before moving on from a slow page")
    ap.add_argument("--settle", type=float, default=20,
                    help="seconds to wait after the last page")
    ap.add_argument("--samples", type=int, default=2)
    ap.add_argument("--sample-gap", type=float, default=3)
    ap.add_argument("--discard-first", action="store_true",
                    help="do one throwaway run first (warms disk caches)")
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    sites = read_sites(args.sites)
    candidates = json.load(open(os.path.join(HERE, "candidates.json")))
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    new = not os.path.exists(args.out)
    with open(args.out, "a", newline="") as f:
        w = csv.DictWriter(f, FIELDS)
        if new:
            w.writeheader()
        if args.discard_first:
            one_run(args, args.variants[0], 0, sites, candidates)
        for rnd in range(1, args.runs + 1):
            for v in args.variants:
                try:
                    row = one_run(args, v, rnd, sites, candidates)
                except Exception as e:  # a stuck or crashed run
                    print(json.dumps({"variant": v, "round": rnd, "error": str(e)}), flush=True)
                    continue
                w.writerow(row)
                f.flush()
                print(json.dumps(row), flush=True)


if __name__ == "__main__":
    main()
