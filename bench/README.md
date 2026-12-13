# Benchmarks

How Muzzle's memory numbers are made, so you can check them or make your
own.

## Tools

- `ffdriver.py` starts Firefox on a fresh profile and drives it over
  Marionette, Firefox's built-in remote protocol. It doesn't use
  geckodriver or Selenium: geckodriver rewrites the profile's `user.js`
  with about 55 test prefs of its own, which would make "stock" not stock.
  It also turns off Marionette's own "recommended" prefs
  (`remote.prefs.recommended`), which would otherwise switch off
  telemetry, Safe Browsing and tab unloading in every profile it drives.
  The only prefs added to every profile, stock and Muzzle alike, are in
  `HARNESS_PREFS`: they stop first-run pages and dialogs.
- `bench.py` runs the memory benchmark and writes one CSV row per run.
- `unload.py` tests tab unloading (see below).
- `summarize.py` turns a CSV into the tables in the main README.
- `prefcheck.py` checks that every pref in `user.js` exists, takes effect
  and differs from Firefox's default.

Standard library Python only. You need Firefox, and Xvfb for a display if
you don't want windows popping up:

```bash
nix-shell -p xvfb-run --run "xvfb-run -a -s '-screen 0 1920x1080x24' python3 bench/bench.py --firefox $(which firefox) --runs 4 --out bench/results/mine.csv stock muzzle"
```

```bash
python3 bench/summarize.py bench/results/mine.csv --baseline stock
```

On NixOS, point `--firefox` at the real binary
(`.../lib/firefox*/firefox` or `.../bin/firefox` of the `firefox-bin`
package), not a wrapper that picks its own profile.

## Method

One run:

1. Make a new, empty profile with the variant's prefs.
2. Start Firefox and wait 5 seconds for startup work to finish.
3. Open one tab per line of `sites.txt` (12 tabs). Each tab loads the
   first URL, then the second, so it has a page in its back history for
   the back/forward cache. Pages still loading after 15 seconds keep
   loading in their tab and are counted as "slow".
4. Switch to the first tab, so the others are in the background.
5. Wait 20 seconds, then read memory twice, 3 seconds apart, and average.
6. Quit and delete the profile.

Memory is the proportional set size (PSS) summed over Firefox and all its
child processes, from `/proc/<pid>/smaps_rollup`. PSS splits shared pages
between the processes that share them, so the sum is close to what
Firefox really costs the machine. USS (private memory only) is recorded
too.

Variants run in turn (A, B, A, B, ...) so slow changes in the network or
the machine hit all of them alike. `--discard-first` throws away a first
warm-up run; the published runs didn't use it, to save time.

## Caveats

- The sites are real and change between runs: ads, recommendations, A/B
  tests. That's noise, and with few runs per variant, differences of a
  few percent may be just that. The range column shows how much runs
  varied.
- Strict tracking protection blocks trackers and ads, which is a large
  part of the difference between stock and Muzzle. That's a real effect,
  but it depends on the sites you visit.
- Xvfb has no GPU, so Firefox uses software rendering. GPU memory isn't
  counted either way.
- 12 tabs on one machine with 14 GB of RAM. Firefox sizes some caches by
  how much RAM you have, so other machines will see other numbers.

## Tab unloading

Firefox can unload background tabs when memory runs low, but on Linux
that's off by default (`browser.tabs.unloadOnLowMemory`). When it's on,
Firefox polls `/proc/meminfo` and, once available memory drops to 5% of
RAM or 200 MB, unloads the tab you haven't used for longest (if it's been
idle for 10 minutes), and repeats while memory stays low.

Running the test machine out of memory would take the desktop with it, so
`unload.py` calls the same function Firefox's memory watcher calls,
`TabUnloader.unloadTabAsync()`, once per tab, with and without the pref.
It skips the 10-minute idle check. So it shows how much memory unloading
frees and that the pref is what turns it on. It doesn't show how often
you'd hit low memory in practice.

## Budget

The published results came from a 15-minute budget, which is not much:

- Each memory tweak got **one** run on top of Muzzle's privacy prefs, to
  see whether it helps at all. One run can't separate a small effect from
  noise, so only clear wins went in.
- The tab-unloading test got one run per variant.
- The final stock-versus-Muzzle comparison got **two** runs each,
  interleaved.

Tweaks that didn't help, or weren't tested, aren't in `user.js`. With
`dom.ipc.processPrelaunch.enabled = false` (no spare content process)
Firefox stopped answering the test harness, so that one went untested and
stays out. Run more rounds yourself if you want tighter numbers; the
commands are above.
