#!/usr/bin/env bash
# Install Muzzle's user.js into a Firefox profile, after backing it up.
#
#   scripts/install.sh            install into the default profile
#   scripts/install.sh -n NAME    install into the profile called NAME
#   scripts/install.sh -p DIR     install into the profile directory DIR
#   scripts/install.sh --list     list profiles
#
# Options:
#   -o FILE   overrides to append (default: user-overrides.js next to
#             user.js, if it exists)
#   --merge   keep an existing non-Muzzle user.js by appending it after
#             Muzzle, so its values win
#   --replace replace an existing non-Muzzle user.js (it's backed up)
#   -y        don't ask for confirmation
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"

repo=$(dirname "$here")
src="${MUZZLE_USER_JS:-$repo/user.js}"
overrides=""
overrides_set=0
want_dir="" want_name="" mode="" yes=0

usage() { sed -n '2,17s/^# \{0,1\}//p' "$0"; exit "${1:-0}"; }

while [ $# -gt 0 ]; do
  case "$1" in
    -p) want_dir="${2:?-p needs a directory}"; shift 2 ;;
    -n) want_name="${2:?-n needs a name}"; shift 2 ;;
    -o) overrides="${2:?-o needs a file}"; overrides_set=1; shift 2 ;;
    --merge) mode=merge; shift ;;
    --replace) mode=replace; shift ;;
    -y|--yes) yes=1; shift ;;
    --list) print_profiles; exit 0 ;;
    -h|--help) usage ;;
    *) say "unknown option: $1" >&2; usage 1 ;;
  esac
done

[ -f "$src" ] || die "can't find user.js at $src"
if [ "$overrides_set" = 0 ] && [ -f "$repo/user-overrides.js" ]; then
  overrides="$repo/user-overrides.js"
fi
[ -z "$overrides" ] || [ -f "$overrides" ] || die "no such overrides file: $overrides"

pick_profile "$want_dir" "$want_name"
check_not_running "$PROFILE"

existing="$PROFILE/user.js"
if [ -f "$existing" ] && ! is_muzzle_userjs "$existing" && [ -z "$mode" ]; then
  die "$existing exists and isn't Muzzle's. Use --merge to keep its prefs \
(they're appended after Muzzle and win) or --replace to set it aside. \
Either way it's backed up first."
fi

say "Profile:   $PROFILE"
say "user.js:   $src"
[ -z "$overrides" ] || say "Overrides: $overrides"
if [ "$yes" = 0 ]; then
  printf 'Install Muzzle here? [y/N] '
  read -r answer
  case "$answer" in y|Y|yes) ;; *) say "Nothing changed."; exit 0 ;; esac
fi

# Back up what we're about to change.
stamp=$(date +%Y%m%d-%H%M%S)
backup="$PROFILE/$BACKUP_DIR_NAME/$stamp"
mkdir -p "$backup"
for f in prefs.js user.js; do
  [ -f "$PROFILE/$f" ] && cp -p "$PROFILE/$f" "$backup/$f"
done
# Remember whether the old user.js was someone else's, so uninstall can
# put it back.
if [ -f "$existing" ] && ! is_muzzle_userjs "$existing"; then
  touch "$backup/foreign-user.js"
fi

tmp=$(mktemp "$PROFILE/.user.js.XXXXXX")
{
  cat "$src"
  if [ -n "$overrides" ]; then
    printf '\n/*** OVERRIDES: %s ***/\n' "$(basename "$overrides")"
    cat "$overrides"
  fi
  if [ "$mode" = merge ] && [ -f "$existing" ] && ! is_muzzle_userjs "$existing"; then
    printf '\n%s\n' "$MERGE_MARKER"
    cat "$existing"
  elif is_muzzle_userjs "$existing" && grep -qF "$MERGE_MARKER" "$existing"; then
    # Updating Muzzle: carry over what an earlier --merge added.
    printf '\n'
    sed -n "\\|^$(printf '%s' "$MERGE_MARKER" | sed 's/[*.[\\^$]/\\&/g')\$|,\$p" "$existing"
  fi
} > "$tmp"
mv "$tmp" "$existing"

say "Installed. Backup in $backup"
say "Start Firefox and check about:config, or run scripts/uninstall.sh to undo."
