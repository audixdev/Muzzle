#!/usr/bin/env bash
# Remove Muzzle from a Firefox profile.
#
#   scripts/uninstall.sh                 clean the default profile
#   scripts/uninstall.sh -n NAME         ... the profile called NAME
#   scripts/uninstall.sh -p DIR          ... the profile directory DIR
#   scripts/uninstall.sh --restore       put back the latest backup instead
#   scripts/uninstall.sh --restore STAMP put back a specific backup
#   scripts/uninstall.sh --list-backups  list backups
#   scripts/uninstall.sh --prefs-only    only reset prefs.js; leave user.js
#
# Removing user.js alone isn't enough: Firefox has already copied its
# values into prefs.js and keeps them. So the default "clean" mode removes
# user.js and deletes, from prefs.js, every pref it set plus the ones
# Strict tracking protection set for itself. Those go back to Firefox's
# defaults; anything else you changed stays. If install.sh set aside a
# user.js of yours, it's put back.
#
# --restore instead puts back prefs.js and user.js exactly as they were at
# install time, which also undoes any settings you changed since.
#
# --prefs-only is for profiles where something else writes user.js, such as
# the Home Manager module: turn Muzzle off there first, then run this to
# reset the prefs listed in Muzzle's own user.js.
#
#   -y   don't ask for confirmation
set -euo pipefail

# When run straight from the web (curl ... | bash), there's no checkout to find
# lib.sh and user.js in. Fetch the latest release (or MUZZLE_REF, a tag or
# branch) into a temporary directory and run this script from there.
if [ ! -f "${BASH_SOURCE[0]:-}" ]; then
  self=uninstall.sh
  command -v curl >/dev/null || { echo "muzzle: needs curl" >&2; exit 1; }
  ref="${MUZZLE_REF:-}"
  if [ -z "$ref" ]; then
    # /releases/latest redirects to /releases/tag/<tag>.
    ref=$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
      https://github.com/audixdev/Muzzle/releases/latest) || ref=""
    ref=${ref##*/}
    case "$ref" in v[0-9]*) ;; *) echo "muzzle: couldn't find the latest release" >&2; exit 1 ;; esac
  fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  mkdir "$tmp/scripts"
  for f in scripts/lib.sh scripts/install.sh scripts/uninstall.sh user.js; do
    curl -fsSL -o "$tmp/$f" "https://raw.githubusercontent.com/audixdev/Muzzle/$ref/$f" \
      || { echo "muzzle: couldn't download $f from $ref" >&2; exit 1; }
  done
  echo "Muzzle $ref"
  # stdin is this script, so questions go to the terminal instead.
  rc=0
  if (: < /dev/tty) 2>/dev/null; then
    MUZZLE_FROM_WEB=1 bash "$tmp/scripts/$self" "$@" < /dev/tty || rc=$?
  else
    MUZZLE_FROM_WEB=1 bash "$tmp/scripts/$self" "$@" < /dev/null || rc=$?
  fi
  exit "$rc"
fi

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"

# Prefs that Firefox itself writes when tracking protection is set to
# Strict (ContentBlockingPrefs.sys.mjs, Firefox 162). Without
# browser.contentblocking.category, Firefox works the category out from
# these, so they have to go too.
STRICT_PREFS="
browser.contentblocking.category
network.cookie.cookieBehavior
network.cookie.cookieBehavior.optInPartitioning
network.cookie.cookieBehavior.pbmode
network.http.referer.disallowCrossSiteRelaxingDefault
network.http.referer.disallowCrossSiteRelaxingDefault.top_navigation
network.lna.blocking
network.lna.etp.enabled
privacy.annotate_channels.strict_list.enabled
privacy.bounceTrackingProtection.mode
privacy.fingerprintingProtection
privacy.fingerprintingProtection.pbmode
privacy.query_stripping.enabled
privacy.query_stripping.enabled.pbmode
privacy.trackingprotection.allow_list.baseline.enabled
privacy.trackingprotection.allow_list.convenience.enabled
privacy.trackingprotection.consentmanager.skip.enabled
privacy.trackingprotection.consentmanager.skip.pbmode.enabled
privacy.trackingprotection.cryptomining.enabled
privacy.trackingprotection.emailtracking.enabled
privacy.trackingprotection.emailtracking.pbmode.enabled
privacy.trackingprotection.enabled
privacy.trackingprotection.fingerprinting.enabled
privacy.trackingprotection.pbmode.enabled
privacy.trackingprotection.socialtracking.enabled
"

want_dir="" want_name="" mode=clean stamp="" yes=0

usage() { sed -n '2,28s/^# \{0,1\}//p' "$0"; exit "${1:-0}"; }

while [ $# -gt 0 ]; do
  case "$1" in
    -p) want_dir="${2:?-p needs a directory}"; shift 2 ;;
    -n) want_name="${2:?-n needs a name}"; shift 2 ;;
    --restore)
      mode=restore; shift
      if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then stamp="$1"; shift; fi ;;
    --list-backups) mode=list; shift ;;
    --prefs-only) mode=prefs; shift ;;
    -y|--yes) yes=1; shift ;;
    -h|--help) usage ;;
    *) say "unknown option: $1" >&2; usage 1 ;;
  esac
done

pick_profile "$want_dir" "$want_name"
backups="$PROFILE/$BACKUP_DIR_NAME"

if [ "$mode" = list ]; then
  if [ -d "$backups" ]; then ls -1 "$backups"; else say "No backups in $PROFILE."; fi
  exit 0
fi

check_not_running "$PROFILE"

confirm() {
  [ "$yes" = 1 ] && return 0
  printf '%s [y/N] ' "$1"
  read -r answer || answer=""
  case "$answer" in y|Y|yes) return 0 ;; *) say "Nothing changed."; exit 0 ;; esac
}

latest_backup() {
  [ -d "$backups" ] || return 0
  # Install backups are named by timestamp; skip before-* safety copies.
  find "$backups" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' -printf '%f\n' | sort | tail -n1
}

if [ "$mode" = restore ]; then
  [ -n "$stamp" ] || stamp=$(latest_backup)
  [ -n "$stamp" ] && [ -d "$backups/$stamp" ] || die "no backup to restore in $backups"
  say "Profile: $PROFILE"
  say "Restore prefs.js and user.js from backup $stamp?"
  say "Settings you changed after that backup will be lost."
  confirm "Restore?"
  # Keep the current state too, in case this was the wrong call.
  undo="$backups/before-restore-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$undo"
  for f in prefs.js user.js; do
    [ -f "$PROFILE/$f" ] && cp -p "$PROFILE/$f" "$undo/$f"
  done
  rm -f "$PROFILE/user.js"
  for f in prefs.js user.js; do
    [ -f "$backups/$stamp/$f" ] && cp -p "$backups/$stamp/$f" "$PROFILE/$f"
  done
  say "Restored backup $stamp. The state before this restore is in $undo"
  exit 0
fi

# Clean and prefs-only modes.
userjs="$PROFILE/user.js"
if [ "$mode" = prefs ]; then
  source_js="${MUZZLE_USER_JS:-$(dirname "$here")/user.js}"
  [ -f "$source_js" ] || die "can't find Muzzle's user.js at $source_js"
  if is_muzzle_userjs "$userjs" || grep -qF "$MUZZLE_MARKER" "$userjs" 2>/dev/null; then
    die "$userjs still contains Muzzle, so Firefox would set its prefs again. Remove it there first (for Home Manager: programs.muzzle.enable = false, then switch)."
  fi
  say "Profile: $PROFILE"
  say "This resets the prefs Muzzle sets to Firefox's defaults. user.js is left alone."
  confirm "Reset?"
else
  source_js="$userjs"
  is_muzzle_userjs "$userjs" || die "$userjs isn't Muzzle's (or is missing). See --prefs-only or --restore."
  say "Profile: $PROFILE"
  say "This removes user.js and resets the prefs Muzzle set to Firefox's defaults."
  confirm "Uninstall?"
fi

undo="$backups/before-uninstall-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$undo"
for f in prefs.js user.js; do
  [ -f "$PROFILE/$f" ] && cp -p "$PROFILE/$f" "$undo/$f"
done

names=$(mktemp)
trap 'rm -f "$names"' EXIT
# shellcheck disable=SC2086 # split the list on whitespace on purpose
{ pref_names "$source_js"; printf '%s\n' $STRICT_PREFS; } | sort -u > "$names"

if [ -f "$PROFILE/prefs.js" ]; then
  tmp=$(mktemp "$PROFILE/.prefs.js.XXXXXX")
  # Drop every user_pref line whose name is in the list. Exact matches
  # only, so similarly named prefs are left alone.
  awk -v list="$names" '
    BEGIN { while ((getline n < list) > 0) drop[n] = 1 }
    match($0, /^user_pref\("[^"]*"/) {
      name = substr($0, 12, RLENGTH - 12)
      if (name in drop) { removed++; next }
    }
    { print }
    END { print removed + 0 > "/dev/stderr" }
  ' "$PROFILE/prefs.js" > "$tmp" 2> "$tmp.count"
  removed=$(cat "$tmp.count"); rm -f "$tmp.count"
  mv "$tmp" "$PROFILE/prefs.js"
else
  removed=0
fi
if [ "$mode" = prefs ]; then
  say "Reset $removed pref(s) in prefs.js."
  say "The state before this is in $undo"
  exit 0
fi
rm -f "$userjs"

# Put back a user.js that install.sh set aside: the newest backup that
# holds one (a later reinstall backs up Muzzle's own user.js instead).
stamp=""
if [ -d "$backups" ]; then
  stamp=$(find "$backups" -mindepth 2 -maxdepth 2 -name foreign-user.js -printf '%h\n' \
    | xargs -r -n1 basename | sort | tail -n1)
fi
if [ -n "$stamp" ] && [ -f "$backups/$stamp/user.js" ]; then
  cp -p "$backups/$stamp/user.js" "$userjs"
  say "Put back your previous user.js from backup $stamp."
fi

say "Removed user.js and reset $removed pref(s) in prefs.js."
say "The state before uninstalling is in $undo"
