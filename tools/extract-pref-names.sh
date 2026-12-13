#!/usr/bin/env bash
# Print every pref name a Firefox build knows about, one per line.
#
#   tools/extract-pref-names.sh /path/to/firefox-dir > known-prefs.txt
#
# The directory is the one holding libxul.so and omni.ja (for the official
# tarball, the "firefox" folder). Names come from four places:
#   - default prefs in greprefs.js and browser/defaults/preferences/*.js
#   - static prefs compiled into libxul.so
#   - pref-like strings in the bundled JS, which is where prefs that are
#     only read with a fallback live
#   - New Tab's pref registry (ActivityStream.sys.mjs)
# The last two are approximate: they list every dotted lowercase string, so
# a name showing up here means Firefox's code mentions it, not that it's
# read as a pref. lint-prefs.py uses it to catch dead and made-up prefs;
# bench/prefcheck.py does the exact check in a running browser.
#
# Needs unzip and strings (binutils). Python's zipfile can't read omni.ja.
set -euo pipefail

dir="${1:?usage: $0 FIREFOX_DIR}"
[ -f "$dir/libxul.so" ] && [ -f "$dir/omni.ja" ] || {
  echo "no libxul.so and omni.ja in $dir" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# unzip exits 1 on the jar's unusual layout but extracts fine.
unzip -qo "$dir/omni.ja" -d "$tmp/gre" >/dev/null 2>&1 || true
unzip -qo "$dir/browser/omni.ja" -d "$tmp/browser" >/dev/null 2>&1 || true
[ -f "$tmp/gre/greprefs.js" ] || { echo "couldn't unpack $dir/omni.ja" >&2; exit 1; }

name='[a-z][a-zA-Z0-9_-]*(\.[a-zA-Z0-9_-]+)+'
{
  find "$tmp" -name '*.js' -path '*pref*' -exec cat {} + \
    | grep -oE '^\s*(pref|sticky_pref)\("[^"]+"' | sed -E 's/.*\("//; s/"$//'
  strings -n 4 "$dir/libxul.so" | grep -xE "$name"
  find "$tmp" -type f \( -name '*.js' -o -name '*.mjs' -o -name '*.json' \) -exec cat {} + \
    | grep -oE "[\"']${name}[\"']" | tr -d "\"'"
  # New Tab registers its prefs under browser.newtabpage.activity-stream.,
  # by short name in PREFS_CONFIG and as "feeds." + name for each feed.
  as=$(find "$tmp/browser" -name ActivityStream.sys.mjs | head -n1)
  if [ -n "$as" ]; then
    awk '/^[[:space:]]*\[$/ { getline; print }' "$as" | grep -oE '"[^"]+"' | tr -d '"' \
      | sed 's/^/browser.newtabpage.activity-stream./'
    grep -oE '^[[:space:]]{4}name: "[^"]+"' "$as" | grep -oE '"[^"]+"' | tr -d '"' \
      | sed 's/^/browser.newtabpage.activity-stream.feeds./'
  fi
} | sort -u
