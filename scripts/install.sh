#!/usr/bin/env bash
# Install Muzzle's user.js into a Firefox profile, after backing it up.
#
#   scripts/install.sh            install into the default profile
#   scripts/install.sh -n NAME    install into the profile called NAME
#   scripts/install.sh -p DIR     install into the profile directory DIR
#   scripts/install.sh --list     list profiles
#   scripts/install.sh --check    report Muzzle prefs something else changed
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
want_dir="" want_name="" mode="" yes=0 check=0

usage() { sed -n '2,18s/^# \{0,1\}//p' "$0"; exit "${1:-0}"; }

while [ $# -gt 0 ]; do
  case "$1" in
    -p) want_dir="${2:?-p needs a directory}"; shift 2 ;;
    -n) want_name="${2:?-n needs a name}"; shift 2 ;;
    -o) overrides="${2:?-o needs a file}"; overrides_set=1; shift 2 ;;
    --merge) mode=merge; shift ;;
    --replace) mode=replace; shift ;;
    -y|--yes) yes=1; shift ;;
    --list) print_profiles; exit 0 ;;
    --check) check=1; shift ;;
    -h|--help) usage ;;
    *) say "unknown option: $1" >&2; usage 1 ;;
  esac
done

# Compare what the installed user.js asks for with what Firefox last saved
# in prefs.js. Firefox rewrites prefs.js soon after any change, so this
# works with Firefox open. Exits 1 if anything differs.
run_check() {
  local userjs="$PROFILE/user.js" prefs="$PROFILE/prefs.js" report files f hits missing problems=0
  is_muzzle_userjs "$userjs" || die "Muzzle isn't installed in $PROFILE."
  [ -f "$prefs" ] || die "no prefs.js in $PROFILE yet. Start Firefox once, then check again."

  say "Profile: $PROFILE"
  if [ "$prefs" -ot "$userjs" ]; then
    say "Firefox hasn't saved prefs.js since Muzzle was installed. Start it"
    say "once for a real answer; until then this compares against the old prefs."
  fi

  report=$(awk -F'\t' '
    FNR == NR { want[$1] = $2; order[++n] = $1; next }
    { have[$1] = $2 }
    END {
      for (k = 1; k <= n; k++) {
        p = order[k]
        if (!(p in have)) print "missing\t" p
        else if (have[p] != want[p]) print "changed\t" p "\t" want[p] "\t" have[p]
      }
    }' <(pref_values "$userjs") <(pref_values "$prefs"))

  say "Checked $(pref_values "$userjs" | grep -c .) prefs from user.js."
  if grep -q '^changed' <<< "$report"; then
    problems=1
    say ""
    say "Overridden (prefs.js has a different value than user.js):"
    printf '%s\n' "$report" | awk -F'\t' '$1 == "changed" {
      printf "  %s\n      user.js: %s    now: %s\n", $2, $3, $4 }'
    say "A change made in Settings or about:config lasts until Firefox restarts,"
    say "when user.js sets it back. One that's still here after a restart comes"
    say "from an extension or something else that sets prefs at startup."
  fi

  files=$(admin_pref_files "$PROFILE")
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    hits=$(pref_values "$userjs" | cut -f1 | while IFS= read -r p; do
      grep -qF "\"$p\"" "$f" && printf '  %s\n' "$p"
    done || true)
    say ""
    say "Administrator settings: $f"
    if [ -n "$hits" ]; then
      problems=1
      say "These Muzzle prefs are set there, and probably locked:"
      printf '%s\n' "$hits"
    else
      say "It names no Muzzle pref, but a policy such as DisableTelemetry"
      say "can still lock prefs without naming them."
    fi
    say "about:policies in Firefox shows what's in effect."
  done <<< "$files"
  case "$(uname -s)" in
    Darwin)
      for f in "/Library/Managed Preferences/org.mozilla.firefox.plist" \
               /Library/Preferences/org.mozilla.firefox.plist; do
        [ -f "$f" ] && { say ""; say "macOS policies are set in $f; see about:policies."; }
      done ;;
  esac

  missing=$(grep -c '^missing' <<< "$report" || true)
  if [ "$missing" -gt 0 ]; then
    say ""
    say "Not in prefs.js: $missing. Firefox doesn't save a pref that's at its"
    say "default value, so these are most likely fine."
  fi
  if [ "$problems" = 0 ]; then
    say ""
    say "Nothing is overriding Muzzle."
  fi
  return "$problems"
}

[ -f "$src" ] || die "can't find user.js at $src"
if [ "$overrides_set" = 0 ] && [ -f "$repo/user-overrides.js" ]; then
  overrides="$repo/user-overrides.js"
fi
[ -z "$overrides" ] || [ -f "$overrides" ] || die "no such overrides file: $overrides"

pick_profile "$want_dir" "$want_name"
if [ "$check" = 1 ]; then
  rc=0; run_check || rc=$?
  exit "$rc"
fi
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
