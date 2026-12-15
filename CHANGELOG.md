# Changelog

All notable changes to Muzzle. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions
follow [Semantic Versioning](https://semver.org/): a major version for
changes that may break sites or remove a setting people rely on, a minor
version for new prefs, a patch version for fixes and Firefox updates.

## [Unreleased]

## [1.2.0] - 2026-12-15

### Added
- One-command install and uninstall without a clone:
  `curl -fsSL https://raw.githubusercontent.com/audixdev/Muzzle/main/scripts/install.sh | bash`.
  Piped in, the scripts download the latest release (or `MUZZLE_REF`)
  into a temporary folder and run from there.
- The install script also looks for overrides in
  `~/.config/muzzle/user-overrides.js`.

## [1.1.0] - 2026-12-14

### Added
- `scripts/install.sh --check` lists Muzzle prefs that `prefs.js` shows
  with a different value (from Settings, `about:config` or an extension),
  plus those set by enterprise policies or autoconfig.
- The weekly CI check opens an issue when Firefox beta no longer knows a
  Muzzle pref, updates it if the list changes, and closes it once the beta
  knows every pref again.

## [1.0.1] - 2026-12-13

### Fixed
Update installation instructions to include macOS profile path (~/Library/Application Support/Firefox)

### Added

## [1.0.0] - 2026-12-13

First release, checked against Firefox 162.

### Added
- `user.js` with prefs for telemetry, studies, crash reports, sponsored
  content, search suggestions, Strict tracking protection, HTTPS-Only,
  prefetching, AI features and memory. Each pref is commented with what it
  does and what it costs.
- `user-overrides.example.js` for undoing or extending Muzzle.
- `scripts/install.sh` and `scripts/uninstall.sh` for Linux, with backups,
  a clean uninstall that resets Muzzle's prefs, and a full restore.
- Nix flake with a package and a Home Manager module.
- CI that checks every pref exists in the current Firefox release (and
  beta), lints the scripts and runs `nix flake check`.
- A workflow that drafts a GitHub release with the changes since the last
  one.
- Benchmark tools and the results for Firefox 162 in `bench/`.
### Removed
- `app.normandy.enabled` and `app.normandy.api_url`. Normandy is an empty
  shell in Firefox 162 and removed in 163 (caught by the beta CI check).
  Studies stay off through `app.shield.optoutstudies.enabled` and the
  telemetry upload switch, which Nimbus checks before enrolling anyone.

[Unreleased]: https://github.com/audixdev/Muzzle/compare/v1.2.0...HEAD
[1.0.0]: https://github.com/audixdev/Muzzle/releases/tag/v1.0.0
[1.0.1]: https://github.com/audixdev/Muzzle/releases/tag/v1.0.1
[1.1.0]: https://github.com/audixdev/Muzzle/releases/tag/v1.1.0
[1.2.0]: https://github.com/audixdev/Muzzle/releases/tag/v1.2.0
