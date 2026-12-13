<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/lockup-dark.svg">
    <img src="branding/lockup-light.svg" alt="Muzzle: Private by default. Light by design." width="460">
  </picture>
</p>

<p align="center"><b>Private by default. Light by design.</b></p>

<p align="center">
  <a href="https://github.com/audixdev/Muzzle/actions/workflows/ci.yml"><img src="https://github.com/audixdev/Muzzle/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MPL--2.0-17404F" alt="License: MPL-2.0"></a>
  <a href="#what-it-changes"><img src="https://img.shields.io/badge/Firefox-162-17404F" alt="Checked against Firefox 162"></a>
  <a href="#nix-and-home-manager"><img src="https://img.shields.io/badge/Nix-flake-17404F" alt="Nix flake"></a>
</p>

<p align="center">
  <img src="branding/mascot/hush-hushing.svg" alt="Hush the fox, paw to its mouth" width="140">
</p>

Muzzle is a `user.js` for Firefox. It stops Firefox from talking to
people you didn't ask it to talk to, turns on the privacy features it ships
with but leaves off, and trims some memory use where that's measurably
worth it.

It's small on purpose: about 50 prefs, each with a comment that says what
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
git clone https://github.com/audixdev/Muzzle.git
```

```bash
cd Muzzle && scripts/install.sh
```

The script finds your default profile (in `~/.mozilla/firefox` or
`~/.config/mozilla/firefox`), backs up `prefs.js` and any existing
`user.js` to `muzzle-backup/<date>/` inside the profile, then installs.
Run `scripts/install.sh --list` to see your profiles and `-n NAME` to pick
one.

If the profile already has a `user.js` that isn't Muzzle's, the script
stops and asks you to choose: `--merge` keeps your prefs after Muzzle's
(yours win), `--replace` sets yours aside. Both back it up first.

To install by hand, copy `user.js` into your profile folder (find it in
`about:profiles`) and restart Firefox.

To update, `git pull` and run the install script again. It keeps your
overrides and anything you merged.

## What it changes

| Area | What Muzzle does |
|---|---|
| Telemetry | Turns off technical and interaction data, the daily usage ping, the New Tab ping, search-page categorization, and the pings that run on their own schedule. Points the telemetry server at nothing. |
| Studies | Turns off studies and Normandy, the service that can change prefs remotely. |
| Crash reports | Stops sending tab crash reports. Crashes still go to `about:crashes`. |
| Sponsored content | Removes sponsored shortcuts and stories, recommended stories, the weather widget, Firefox Suggest, add-on recommendations and VPN promos. |
| Search suggestions | Off, including trending searches. |
| Tracking protection | Strict. |
| HTTPS | HTTPS-Only Mode in all windows. |
| Prefetching | No link prefetch, DNS prefetch or speculative connections. |
| AI features | Blocked in AI Controls; chatbot, link-preview key points and suggested tab groups off; the local ML engine off. Translations stays: it runs on your machine. |
| Memory | See [Benchmarks](#benchmarks). |

The details are in the comments in [`user.js`](user.js).

## What breaks

- **Some sites under Strict tracking protection**: embedded videos,
  comment widgets and "log in with" buttons, mostly. Click the shield in
  the address bar to relax it for one site.
- **HTTP-only sites** show a warning page first. You can continue.
- **No search suggestions** while typing in the address bar.
- **No AI features** until you pick them one by one in Settings > AI
  Controls.
- **Crash reports** aren't sent unless you send one by hand.
- **Mozilla gets no data from you.** That's the point, but it also means
  your bugs won't show up in their crash stats.

## Undo

```bash
scripts/uninstall.sh
```

Deleting `user.js` isn't enough: Firefox has already copied its values
into `prefs.js` and keeps them. The uninstall script removes `user.js` and
resets every pref Muzzle set, plus the ones Strict tracking protection set
for itself, to Firefox's defaults. Anything else you changed stays. If the
installer set aside a `user.js` of yours, it comes back.

`scripts/uninstall.sh --restore` instead puts back `prefs.js` and `user.js`
exactly as they were before the install. That also undoes any settings you
changed since. Both make a copy of the current state first.

If something else manages your `user.js` (the Home Manager module, say),
turn Muzzle off there and run `scripts/uninstall.sh --prefs-only`.

BENCHMARKS_SECTION

## Overrides

Copy `user-overrides.example.js` to `user-overrides.js` and uncomment what
you want. The install script appends it after Muzzle, and the last value
wins. Git ignores the file, so updates never touch it. The example has the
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
  runs this every week against the current release and beta.
- `bench/prefcheck.py --firefox PATH` starts Firefox with `user.js` and
  checks each pref exists, takes effect and differs from the default. It
  also shows what Strict mode switched on and which AI features are
  blocked.

## Not affiliated with Mozilla

Muzzle is an independent project. It isn't made, endorsed or supported by
Mozilla. Firefox is a trademark of the Mozilla Foundation.

## License

[MPL-2.0](LICENSE), the same license as Firefox.
