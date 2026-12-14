# shellcheck shell=bash
# Shared helpers for install.sh and uninstall.sh. Sourced, not run.

# shellcheck disable=SC2034 # used by the scripts that source this file
MUZZLE_MARKER="// Muzzle: a privacy-focused, lightweight user.js for Firefox."
# shellcheck disable=SC2034
BACKUP_DIR_NAME="muzzle-backup"
# shellcheck disable=SC2034
MERGE_MARKER="/*** YOUR PREVIOUS user.js (merged by install.sh) ***/"

die() { printf 'muzzle: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

# Directories that can hold profiles.ini. Firefox used ~/.mozilla/firefox
# for years; newer builds may use the XDG config directory instead. On
# macOS it lives under ~/Library/Application Support/Firefox.
firefox_roots() {
  local seen="" d
  for d in "${MOZ_HOME:-$HOME/.mozilla}/firefox" \
           "${XDG_CONFIG_HOME:-$HOME/.config}/mozilla/firefox" \
           "$HOME/Library/Application Support/Firefox"; do
    [ -f "$d/profiles.ini" ] || continue
    case " $seen " in *" $d "*) continue ;; esac
    seen="$seen $d"
    printf '%s\n' "$d"
  done
}

# Print "name<TAB>absolute path<TAB>default flag" for every profile.
list_profiles() {
  local root
  while IFS= read -r root; do
    awk -v root="$root" -F= '
      function flush() {
        if (path != "") {
          p = (rel == "1") ? root "/" path : path
          printf "%s\t%s\t%s\n", name, p, ((def == "1" || p in install_def) ? "default" : "")
        }
        name = ""; path = ""; rel = "1"; def = ""
      }
      FNR == NR {
        # First pass: the [Install...] sections name the profile each
        # Firefox installation actually opens.
        if ($0 ~ /^\[Install/) inst = 1
        else if ($0 ~ /^\[/) inst = 0
        else if (inst && $1 == "Default") {
          d = substr($0, 9)
          install_def[(d ~ /^\//) ? d : root "/" d] = 1
        }
        next
      }
      /^\[/ { flush(); inprof = ($0 ~ /^\[Profile/); next }
      inprof && $1 == "Name" { name = substr($0, 6) }
      inprof && $1 == "Path" { path = substr($0, 6) }
      inprof && $1 == "IsRelative" { rel = $2 }
      inprof && $1 == "Default" { def = $2 }
      END { flush() }
    ' "$root/profiles.ini" "$root/profiles.ini"
  done < <(firefox_roots)
}

# Resolve the target profile from -p DIR or -n NAME, or the default one.
# Sets PROFILE.
pick_profile() {
  local want_dir="$1" want_name="$2" rows defaults count
  if [ -n "$want_dir" ]; then
    [ -d "$want_dir" ] || die "no such profile directory: $want_dir"
    PROFILE=$(cd "$want_dir" && pwd)
    return
  fi
  rows=$(list_profiles)
  [ -n "$rows" ] || die "no Firefox profiles found. Start Firefox once, or pass -p DIR."
  if [ -n "$want_name" ]; then
    PROFILE=$(printf '%s\n' "$rows" | awk -F'\t' -v n="$want_name" '$1 == n { print $2; exit }')
    [ -n "$PROFILE" ] || die "no profile named '$want_name'. Run with --list to see them."
    return
  fi
  count=$(printf '%s\n' "$rows" | wc -l)
  if [ "$count" -eq 1 ]; then
    PROFILE=$(printf '%s\n' "$rows" | cut -f2)
    return
  fi
  defaults=$(printf '%s\n' "$rows" | awk -F'\t' '$3 == "default"')
  if [ "$(printf '%s\n' "$defaults" | grep -c .)" -eq 1 ]; then
    PROFILE=$(printf '%s\n' "$defaults" | cut -f2)
    return
  fi
  say "Several profiles found; pick one with -n NAME or -p DIR:" >&2
  print_profiles >&2
  exit 1
}

print_profiles() {
  [ -n "$(list_profiles)" ] || { say "No Firefox profiles found."; return; }
  list_profiles | awk -F'\t' '{ printf "  %-28s %s%s\n", $1, $2, ($3 ? "  (default)" : "") }'
}

# Refuse to touch a profile Firefox has open: it rewrites prefs.js on exit
# and would undo our changes.
check_not_running() {
  local lock="$1/lock" target pid
  if [ -L "$lock" ]; then
    target=$(readlink "$lock")
    pid=${target##*+}
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      die "Firefox is running with this profile (pid $pid). Close it first."
    fi
  fi
}

is_muzzle_userjs() {
  [ -f "$1" ] && grep -qF "$MUZZLE_MARKER" "$1"
}

# Pref names in a user.js, one per line.
pref_names() {
  sed -n 's/^[[:space:]]*user_pref([[:space:]]*"\([^"]*\)".*/\1/p' "$1" | sort -u
}

# "name<TAB>value" for every user_pref in a user.js or prefs.js, in file
# order, with the last value winning as it does in Firefox. Values are kept
# as written (true, 3, "text"), so they can be compared as strings.
pref_values() {
  awk '
    inblock { if (index($0, "*/")) inblock = 0; next }
    /^[ \t]*\/\*/ { if (!index($0, "*/")) inblock = 1; next }
    /^[ \t]*user_pref[ \t]*\([ \t]*"/ {
      s = $0
      sub(/^[ \t]*user_pref[ \t]*\([ \t]*"/, "", s)
      i = index(s, "\""); if (!i) next
      name = substr(s, 1, i - 1); s = substr(s, i + 1)
      if (!sub(/^[ \t]*,[ \t]*/, "", s)) next
      v = ""
      if (substr(s, 1, 1) == "\"") {
        # A string: read to the closing quote, stepping over escapes.
        v = "\""
        for (j = 2; j <= length(s); j++) {
          c = substr(s, j, 1); v = v c
          if (c == "\\") { j++; v = v substr(s, j, 1) }
          else if (c == "\"") break
        }
      } else if (match(s, /^[^ \t),;]+/)) {
        v = substr(s, 1, RLENGTH)
      }
      if (name == "" || v == "") next
      if (!(name in val)) order[++n] = name
      val[name] = v
    }
    END { for (k = 1; k <= n; k++) printf "%s\t%s\n", order[k], val[order[k]] }
  ' "$1"
}

# Files through which an administrator can set or lock prefs for this
# profile's Firefox, one per line. LastPlatformDir in compatibility.ini is
# the Firefox install this profile last ran with.
admin_pref_files() {
  local dir="" f cfg
  [ -f "$1/compatibility.ini" ] && dir=$(sed -n 's/^LastPlatformDir=//p' "$1/compatibility.ini" | head -n1)
  for f in /etc/firefox/policies/policies.json ${dir:+"$dir/distribution/policies.json"}; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
  [ -n "$dir" ] || return 0
  # Autoconfig: a defaults/pref/*.js file names a .cfg file next to Firefox
  # that can lockPref anything.
  for f in "$dir"/defaults/pref/*.js; do
    [ -f "$f" ] || continue
    cfg=$(sed -n 's/.*"general\.config\.filename"[[:space:]]*,[[:space:]]*"\([^"]*\)".*/\1/p' "$f" | head -n1)
    [ -n "$cfg" ] && [ -f "$dir/$cfg" ] && printf '%s\n' "$dir/$cfg"
  done
  return 0
}
