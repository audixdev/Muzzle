<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/lockup-dark.svg">
    <img src="branding/lockup-light.svg" alt="Muzzle: Private by default. Light by design." width="460">
  </picture>
</p>

<p align="center"><b>Private by default. Light by design.</b></p>

<p align="center">
  <a href="https://github.com/audixdev/Muzzle/actions/workflows/ci.yml"><img src="https://github.com/audixdev/Muzzle/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/audixdev/Muzzle/releases/latest"><img src="https://img.shields.io/github/v/release/audixdev/Muzzle?color=17404F" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MPL--2.0-17404F" alt="License: MPL-2.0"></a>
  <a href="#what-it-changes"><img src="https://img.shields.io/badge/Firefox-162-17404F" alt="Checked against Firefox 162"></a>
  <a href="#nix-and-home-manager"><img src="https://img.shields.io/badge/Nix-flake-17404F" alt="Nix flake"></a>
</p>

<p align="center">
  <img src="branding/mascot/hush-hushing.svg" alt="Hush the fox, paw to its mouth" width="140">
</p>

Muzzle is a `user.js` for Firefox. It stops Firefox from talking to
people you didn't ask it to talk to, turns on the privacy features it ships
with but leaves off, and lets Firefox unload tabs when memory runs low.
That last part is the only memory tweak that clearly earned its place in
our benchmarks, so it's the only one here.

It's small on purpose: 47 prefs, each with a comment that says what
it does and what it costs you. Every pref was checked against the Firefox
162 source and in a running Firefox 162, and the ones that no longer exist
were thrown out. Several popular ones turned out to be dead.

Muzzle doesn't touch site isolation, the sandbox, Safe Browsing or updates.
Those protect you more than anything here does.

- [Install](#install)
- [What it changes](#what-it-changes)
- [What breaks](#what-breaks)
- [Undo](#undo)
- [Benchmarks](#benchmarks)
- [Overrides](#overrides)
- [Nix and Home Manager](#nix-and-home-manager)
- [Checking the prefs yourself](#checking-the-prefs-yourself)

## Install

Close Firefox first. It rewrites its prefs on exit and would undo the
install.

```bash
curl -fsSL https://raw.githubusercontent.com/audixdev/Muzzle/main/scripts/install.sh | bash
```

That downloads the latest release into a temporary folder and runs the
install script from there; nothing is left behind but the installed
`user.js` and its backup. Options go after `bash -s --`, for example:

```bash
curl -fsSL https://raw.githubusercontent.com/audixdev/Muzzle/main/scripts/install.sh | bash -s -- --list
```

To read the script first, open [`scripts/install.sh`](scripts/install.sh). If you'd rather
work from a clone, `git clone https://github.com/audixdev/Muzzle.git`
and run `scripts/install.sh`; every command below works either way.

The script finds your default profile (in `~/.mozilla/firefox`,
`~/.config/mozilla/firefox`, or `~/Library/Application Support/Firefox`
on macOS), backs up `prefs.js` and any existing
`user.js` to `muzzle-backup/<date>/` inside the profile, then installs.
Add `--list` to see your profiles and `-n NAME` to pick one.

If the profile already has a `user.js` that isn't Muzzle's, the script
stops and asks you to choose: `--merge` keeps your prefs after Muzzle's
(yours win), `--replace` sets yours aside. Both back it up first.

To install by hand, copy `user.js` into your profile folder (find it in
`about:profiles`) and restart Firefox.

To update, run the install command again (or `git pull` and
`scripts/install.sh` in a clone). It keeps your overrides and anything you
merged.

To see whether something has overridden Muzzle, run:

```bash
curl -fsSL https://raw.githubusercontent.com/audixdev/Muzzle/main/scripts/install.sh | bash -s -- --check
```

It compares the prefs in your profile's `user.js` with what Firefox last
saved in `prefs.js`, and lists any with a different value. A change made
in Settings or `about:config` lasts until Firefox restarts, when `user.js`
sets it back. One that's still there after a restart comes from an
extension. The check also looks at enterprise policies (`policies.json`)
and autoconfig files and lists the Muzzle prefs they set. Prefs missing
from `prefs.js` are most likely fine, since Firefox doesn't save prefs that
are at their default value. It changes nothing, works with Firefox open,
and exits 1 if it finds an override.

## What it changes

| Area | What Muzzle does |
|---|---|
| Telemetry | Turns off technical and interaction data, the daily usage ping, the New Tab ping, search-page categorization, and the pings that run on their own schedule. Points the telemetry server at nothing. |
| Studies | Turns off studies. |
| Crash reports | Stops sending tab crash reports. Crashes still go to `about:crashes`. |
| Sponsored content | Removes sponsored shortcuts and stories, recommended stories, the weather widget, Firefox Suggest, add-on recommendations and VPN promos. |
| Search suggestions | Off, including trending searches. |
| Tracking protection | Strict. |
| HTTPS | HTTPS-Only Mode in all windows. |
| Prefetching | No link prefetch, DNS prefetch or speculative connections. |
| AI features | Blocked in AI Controls; chatbot, link-preview key points and suggested tab groups off; the local ML engine off. Translations stays: it runs on your machine. |
| Memory | Unloads background tabs when the system runs low on memory (off by default on Linux). See [Benchmarks](#benchmarks). |

The details are in the comments in [`user.js`](user.js).

## What breaks

- **Some sites under Strict tracking protection**: embedded videos,
  comment widgets and "log in with" buttons, mostly. Click the shield in
  the address bar to relax it for one site.
- **HTTP-only sites** show a warning page first. You can continue.
- **No search suggestions** while typing in the address bar.
- **Unloaded tabs reload** when you click them, and may lose what you
  typed or where a video was. This only happens when memory runs low.
- **No AI features** until you pick them one by one in Settings > AI
  Controls.
- **Crash reports** aren't sent unless you send one by hand.
- **Mozilla gets no data from you.** That's the point, but it also means
  your bugs won't show up in their crash stats.

## Undo

```bash
curl -fsSL https://raw.githubusercontent.com/audixdev/Muzzle/main/scripts/uninstall.sh | bash
```

(or `scripts/uninstall.sh` in a clone).

Deleting `user.js` isn't enough: Firefox has already copied its values
into `prefs.js` and keeps them. The uninstall script removes `user.js` and
resets every pref Muzzle set, plus the ones Strict tracking protection set
for itself, to Firefox's defaults. Anything else you changed stays. If the
installer set aside a `user.js` of yours, it comes back.

`--restore` instead puts back `prefs.js` and `user.js`
exactly as they were before the install. That also undoes any settings you
changed since. Both make a copy of the current state first.

If something else manages your `user.js` (the Home Manager module, say),
turn Muzzle off there and run the uninstall command with
`--prefs-only`.

## Benchmarks

Firefox 162.0 on Linux, 12 tabs of real sites (Wikipedia, GitHub, MDN,
YouTube, Reddit, Hacker News, BBC, the Guardian, Stack Overflow, Python
docs, OpenStreetMap, IMDb), a fresh profile per run, runs interleaved.
Memory is PSS summed over every Firefox process, 20 seconds after the last
page. The full method, the caveats and the raw CSVs are in
[`bench/`](bench/).

The budget was 15 minutes, so these are small samples: read them as "no
worse, a bit better", not as precise figures.

**Stock vs Muzzle, plenty of free memory** (2 runs each)

| | Memory, median | Range | Page load, median |
|---|---|---|---|
| Stock | 1864 MB | 1804–1925 MB | 578 ms |
| Muzzle | 1830 MB | 1800–1858 MB | 462 ms |
| Difference | −1.9% | | −20% |

The memory difference is within the noise: the ranges overlap. Pages
loaded faster, mostly because Strict tracking protection doesn't load
trackers. With two runs, take the exact figure with salt.

**Low memory** (1 run each)

Muzzle turns on unloading background tabs when the system runs low on
memory, which is off by default on Linux. To test it without crashing the
test machine, we called the function Firefox's memory watcher calls once
per tab (details in [`bench/README.md`](bench/README.md#tab-unloading)).

| | Tabs unloaded | Memory before | Memory after | Processes after |
|---|---|---|---|---|
| Unloading off (Linux default) | 0 of 12 | 1770 MB | 1500 MB | 20 |
| Unloading on (Muzzle) | 11 of 12 | 1843 MB | 700 MB | 7 |

That's where Muzzle saves memory: about 800 MB here, when you need it.
When memory isn't short, Firefox keeps all your tabs as they are.

**Tweaks that didn't make it**

These were each tried once on top of Muzzle's privacy prefs. The run
without them timed out, so there was nothing clean to compare against,
and the five landed within 5% of each other, which one run can't tell
apart from noise. None clearly helped, so none are in `user.js`:

| Tweak | Pref | Memory |
|---|---|---|
| One process per site | `dom.ipc.processCount.webIsolated` = 1 | 1747 MB |
| Smaller back/forward cache | `browser.sessionhistory.max_total_viewers` = 2 | 1720 MB |
| 16 MB memory cache | `browser.cache.memory.capacity` = 16384 | 1804 MB |
| 256 MB image cache | `image.mem.surfacecache.max_size_kb` = 262144 | 1806 MB |
| No preloaded New Tab | `browser.newtab.preload` = false | 1748 MB |

Turning off the spare content process
(`dom.ipc.processPrelaunch.enabled`) made Firefox stop answering the test
harness, so it went untested and stays out. Smaller session history and
less frequent session saving were dropped to fit the time budget. If you
have an afternoon, the commands to run more rounds are in
[`bench/README.md`](bench/README.md).

## Overrides

Copy [`user-overrides.example.js`](user-overrides.example.js) to
`~/.config/muzzle/user-overrides.js` (or to `user-overrides.js` in a
clone) and uncomment what you want. The install script appends it after
Muzzle, and the last value wins. Updates never touch it, and `-o FILE`
picks a different file. The example has the
common ones: suggestions back on, Standard tracking protection, a blank
new tab.

## Nix and Home Manager

```nix
{
  inputs.muzzle.url = "github:audixdev/Muzzle";

  # in your Home Manager configuration:
  imports = [ inputs.muzzle.homeManagerModules.default ];

  programs.firefox = {
    enable = true;
    profiles.default = { };
  };

  programs.muzzle = {
    enable = true;
    profiles = [ "default" ];   # names from programs.firefox.profiles
    overrides = ''
      user_pref("browser.search.suggest.enabled", true);
    '';
  };
}
```

Muzzle goes into each profile's `preConfig`, so anything you set in that
profile's `settings` or `extraConfig` overrides it.

The flake also has a package with the files and two commands,
`muzzle-install` and `muzzle-uninstall`:

```bash
nix shell github:audixdev/Muzzle -c muzzle-install --list
```

## Checking the prefs yourself

Firefox renames and removes prefs, and a pref it doesn't know does
nothing, without telling you. Two tools check for that:

- `tools/lint-prefs.py --known FILE` checks that every pref in `user.js`
  appears in a Firefox build, plus syntax, duplicates, comments, and that
  nothing touches site isolation, the sandbox, Safe Browsing or updates.
  `tools/extract-pref-names.sh` makes the list from a Firefox folder. CI
  runs this every week against the current release and beta. When the
  beta drops a pref, `tools/beta-issue.sh` opens an issue naming it, about
  four weeks before that Firefox is released, and closes the issue once
  the beta knows every pref again.
- `bench/prefcheck.py --firefox PATH` starts Firefox with `user.js` and
  checks each pref exists, takes effect and differs from the default. It
  also shows what Strict mode switched on and which AI features are
  blocked.

## Not affiliated with Mozilla

Muzzle is an independent project. It isn't made, endorsed or supported by
Mozilla. Firefox is a trademark of the Mozilla Foundation.

## License

[MPL-2.0](LICENSE), the same license as Firefox.
