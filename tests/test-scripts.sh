#!/usr/bin/env bash
# Exercise install.sh and uninstall.sh against a fake $HOME. No Firefox
# needed; we play Firefox's part by copying user.js values into prefs.js.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
unset MOZ_HOME
root="$XDG_CONFIG_HOME/mozilla/firefox"
mkdir -p "$root/aaaa.default" "$root/bbbb.work"
cat > "$root/profiles.ini" <<'EOF'
[Profile1]
Name=work
IsRelative=1
Path=bbbb.work

[Profile0]
Name=default
IsRelative=1
Path=aaaa.default
Default=1

[Install4F96D1932A9F858E]
Default=aaaa.default
Locked=1

[General]
StartWithLastProfile=1
Version=2
EOF
prof="$root/aaaa.default"
cat > "$prof/prefs.js" <<'EOF'
// Mozilla User Preferences
user_pref("browser.startup.page", 3);
user_pref("general.smoothScroll", false);
EOF
printf 'user_pref("general.smoothScroll", false);\n' > "$prof/user.js"
original_userjs=$(cat "$prof/user.js")

fails=0
check() {  # check DESCRIPTION COMMAND...
  if "${@:2}"; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); fi
}
has_line() { grep -qF -- "$2" "$1"; }
lacks_line() { ! grep -qF -- "$2" "$1"; }

# Firefox's part: user.js values land in prefs.js, and Strict mode writes
# its own prefs.
pretend_firefox_ran() {
  {
    grep '^user_pref(' "$prof/user.js"
    printf 'user_pref("privacy.trackingprotection.enabled", true);\n'
    printf 'user_pref("privacy.fingerprintingProtection", true);\n'
  } >> "$prof/prefs.js"
}

# 1. Profile selection.
check "lists both profiles" sh -c "'$repo/scripts/install.sh' --list | grep -q work"

# 2. A foreign user.js blocks a plain install.
check "refuses to overwrite a foreign user.js" \
  sh -c "! '$repo/scripts/install.sh' -y >/dev/null 2>&1"

# 3. --replace installs into the default profile and backs up.
"$repo/scripts/install.sh" -y --replace > /dev/null
check "installed Muzzle user.js" has_line "$prof/user.js" "// Muzzle: a privacy-focused"
check "installed into the default profile only" test ! -e "$root/bbbb.work/user.js"
backup=$(find "$prof/muzzle-backup" -mindepth 1 -maxdepth 1 -type d | head -n1)
check "backed up prefs.js" test -f "$backup/prefs.js"
check "backed up the old user.js" test -f "$backup/user.js"
check "flagged it as not ours" test -f "$backup/foreign-user.js"

# 4. Uninstall cleans prefs.js and puts the old user.js back.
pretend_firefox_ran
sleep 1  # backups are named by the second
"$repo/scripts/uninstall.sh" -y > /dev/null
check "kept an unrelated pref" has_line "$prof/prefs.js" 'user_pref("browser.startup.page", 3);'
check "removed a Muzzle pref" lacks_line "$prof/prefs.js" "datareporting.healthreport.uploadEnabled"
check "removed the Strict category" lacks_line "$prof/prefs.js" "browser.contentblocking.category"
check "removed a pref Strict set itself" lacks_line "$prof/prefs.js" "privacy.fingerprintingProtection"
check "put the old user.js back" test "$(cat "$prof/user.js")" = "$original_userjs"

# 5. --merge keeps the old prefs after Muzzle's.
sleep 1
"$repo/scripts/install.sh" -y --merge > /dev/null
check "merge kept the old prefs" has_line "$prof/user.js" "YOUR PREVIOUS user.js"
check "merge put Muzzle first" sh -c "head -n1 '$prof/user.js' | grep -q Muzzle"

# 6. A reinstall over Muzzle needs no flag.
sleep 1
"$repo/scripts/install.sh" -y > /dev/null
check "reinstall over Muzzle works" has_line "$prof/user.js" "// Muzzle: a privacy-focused"
check "reinstall kept the merged prefs" has_line "$prof/user.js" "YOUR PREVIOUS user.js"
check "merged prefs appear once" test "$(grep -c 'YOUR PREVIOUS' "$prof/user.js")" = 1

# 7. --restore puts back the latest install backup byte for byte.
pretend_firefox_ran
latest=$(find "$prof/muzzle-backup" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' | sort | tail -n1)
"$repo/scripts/uninstall.sh" -y --restore > /dev/null
check "restore brought back prefs.js" cmp -s "$latest/prefs.js" "$prof/prefs.js"
check "restore brought back user.js" cmp -s "$latest/user.js" "$prof/user.js"

# 8. A running Firefox blocks both scripts.
sleep 300 & fake=$!
ln -s "127.0.0.1:+$fake" "$prof/lock"
check "install refuses while Firefox runs" sh -c "! '$repo/scripts/install.sh' -y >/dev/null 2>&1"
check "uninstall refuses while Firefox runs" sh -c "! '$repo/scripts/uninstall.sh' -y >/dev/null 2>&1"
kill "$fake"; rm "$prof/lock"

# 9. --prefs-only resets prefs.js and leaves a non-Muzzle user.js alone.
printf 'user_pref("general.smoothScroll", false);\n' > "$prof/user.js"
printf 'user_pref("browser.ml.enable", false);\n' >> "$prof/prefs.js"
"$repo/scripts/uninstall.sh" -y --prefs-only > /dev/null
check "prefs-only reset a Muzzle pref" lacks_line "$prof/prefs.js" "browser.ml.enable"
check "prefs-only kept an unrelated pref" has_line "$prof/prefs.js" 'user_pref("browser.startup.page", 3);'
check "prefs-only left user.js alone" has_line "$prof/user.js" "general.smoothScroll"
"$repo/scripts/install.sh" -y --replace > /dev/null
check "prefs-only refuses while user.js has Muzzle" \
  sh -c "! '$repo/scripts/uninstall.sh' -y --prefs-only >/dev/null 2>&1"

# 10. -p and -n pick other profiles.
"$repo/scripts/install.sh" -y -n work > /dev/null
check "-n installs into the named profile" test -f "$root/bbbb.work/user.js"

# 11. --check compares user.js with prefs.js and admin settings.
work="$root/bbbb.work"
check "--check needs a prefs.js" sh -c "! '$repo/scripts/install.sh' -n work --check >/dev/null 2>&1"
sleep 1  # prefs.js must be newer than user.js
grep '^user_pref(' "$work/user.js" > "$work/prefs.js"
check "--check passes when prefs.js matches" sh -c "'$repo/scripts/install.sh' -n work --check >/dev/null"
printf 'user_pref("datareporting.healthreport.uploadEnabled", true);\n' >> "$work/prefs.js"
out=$("$repo/scripts/install.sh" -n work --check) && rc=0 || rc=$?
check "--check fails on an overridden pref" test "$rc" = 1
check "--check names the overridden pref" sh -c "printf '%s' \"\$1\" | grep -q 'datareporting.healthreport.uploadEnabled'" _ "$out"
check "--check doesn't flag matching prefs" sh -c "! printf '%s' \"\$1\" | grep -q 'toolkit.telemetry.server'" _ "$out"
# Firefox installed in a fake dir, with a policy and an autoconfig file.
ff="$work/../firefox-install"
mkdir -p "$ff/distribution" "$ff/defaults/pref"
printf '[Compatibility]\nLastPlatformDir=%s\n' "$ff" > "$work/compatibility.ini"
grep '^user_pref(' "$work/user.js" > "$work/prefs.js"
printf '{"policies": {"Preferences": {"toolkit.telemetry.unified": {"Value": true, "Status": "locked"}}}}\n' \
  > "$ff/distribution/policies.json"
out=$("$repo/scripts/install.sh" -n work --check) && rc=0 || rc=$?
check "--check fails on a policy pref" test "$rc" = 1
check "--check names the policy pref" sh -c "printf '%s' \"\$1\" | grep -q '^  toolkit.telemetry.unified'" _ "$out"
rm "$ff/distribution/policies.json"
printf 'pref("general.config.filename", "corp.cfg");\n' > "$ff/defaults/pref/autoconfig.js"
printf '//\nlockPref("toolkit.telemetry.archive.enabled", true);\n' > "$ff/corp.cfg"
out=$("$repo/scripts/install.sh" -n work --check) && rc=0 || rc=$?
check "--check finds autoconfig locks" sh -c "printf '%s' \"\$1\" | grep -q 'toolkit.telemetry.archive.enabled'" _ "$out"
check "--check fails on an autoconfig lock" test "$rc" = 1

if [ "$fails" -gt 0 ]; then
  printf '\n%d check(s) failed\n' "$fails"
  exit 1
fi
printf '\nall checks passed\n'
