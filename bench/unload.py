#!/usr/bin/env python3
"""Test tab unloading on low memory, with and without Muzzle's pref.

On Linux, Firefox polls /proc/meminfo and, when MemAvailable drops to
browser.low_commit_space_threshold_percent (5%) of RAM or
browser.low_commit_space_threshold_mb (200 MB), calls
TabUnloader.unloadTabAsync(). That function does nothing unless
browser.tabs.unloadOnLowMemory is true, which it isn't by default on Linux.

Running a real machine out of memory to trigger this would risk the
desktop session, so this test calls TabUnloader.unloadTabAsync() directly,
the same entry point the watcher uses, once per open background tab. It
passes 0 as the minimum inactive time; for real, a tab must have been idle
for browser.tabs.min_inactive_duration_before_unload (10 minutes).

    python3 bench/unload.py --firefox FF --runs 2 --out results/x.csv

Variants, both on top of Muzzle's user.js: "unload-on" sets
browser.tabs.unloadOnLowMemory to true, "unload-off" to false (Firefox's
Linux default).
"""

import argparse
import csv
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import bench  # noqa: E402
import ffdriver  # noqa: E402

UNLOAD = """
const done = arguments[arguments.length - 1];
const { TabUnloader } = ChromeUtils.importESModule(
  "moz-src:///browser/components/tabbrowser/TabUnloader.sys.mjs");
(async () => {
  const n = gBrowser.tabs.length;
  for (let i = 0; i < n; i++) {
    await TabUnloader.unloadTabAsync(0);
  }
  done(gBrowser.tabs.filter(t => !t.linkedPanel).length);
})().catch(e => done("error: " + e));
"""

FIELDS = ["variant", "round", "firefox", "tabs", "unloaded",
          "pss_before_mb", "pss_after_mb", "processes_before", "processes_after"]


def measure(ff, settle, samples, gap):
    time.sleep(settle)
    rows = []
    for _ in range(samples):
        rows.append(bench.memory(ff.pids()))
        time.sleep(gap)
    return (sum(r[0] for r in rows) / len(rows), max(r[2] for r in rows))


def one_run(a, variant, rnd, sites):
    extra = {"browser.tabs.unloadOnLowMemory": variant == "unload-on"}
    prof = ffdriver.make_profile(os.path.join(ROOT, "user.js"), extra)
    ff = ffdriver.Firefox(a.firefox, prof)
    try:
        version = ff.js("return Services.appinfo.version;", chrome=True)
        time.sleep(a.warmup)
        for i, urls in enumerate(sites):
            if i > 0:
                ff.new_tab()
            for url in urls:
                try:
                    ff.navigate(url, timeout_ms=int(a.page_timeout * 1000))
                except ffdriver.MarionetteError:
                    pass
        ff.js("gBrowser.selectedTab = gBrowser.tabs[0];", chrome=True)
        before, procs_before = measure(ff, a.settle, a.samples, a.sample_gap)
        unloaded = ff.js_async(UNLOAD, chrome=True)
        after, procs_after = measure(ff, a.settle, a.samples, a.sample_gap)
        return {
            "variant": variant, "round": rnd, "firefox": version,
            "tabs": len(sites), "unloaded": unloaded,
            "pss_before_mb": round(before, 1), "pss_after_mb": round(after, 1),
            "processes_before": procs_before, "processes_after": procs_after,
        }
    finally:
        ff.quit()
        ffdriver.remove_profile(prof)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--firefox", required=True)
    ap.add_argument("--runs", type=int, default=2)
    ap.add_argument("--sites", default=os.path.join(HERE, "sites.txt"))
    ap.add_argument("--warmup", type=float, default=5)
    ap.add_argument("--page-timeout", type=float, default=15)
    ap.add_argument("--settle", type=float, default=15)
    ap.add_argument("--samples", type=int, default=2)
    ap.add_argument("--sample-gap", type=float, default=3)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    sites = bench.read_sites(a.sites)
    new = not os.path.exists(a.out)
    with open(a.out, "a", newline="") as f:
        w = csv.DictWriter(f, FIELDS)
        if new:
            w.writeheader()
        for rnd in range(1, a.runs + 1):
            for v in ("unload-on", "unload-off"):
                row = one_run(a, v, rnd, sites)
                w.writerow(row)
                f.flush()
                print(json.dumps(row), flush=True)


if __name__ == "__main__":
    main()
