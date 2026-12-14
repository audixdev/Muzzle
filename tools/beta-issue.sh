#!/usr/bin/env bash
# Keep one GitHub issue in step with the Firefox beta pref check.
#
#   tools/beta-issue.sh LINT_OUTPUT FIREFOX_VERSION
#
# LINT_OUTPUT is what lint-prefs.py printed against the beta's pref names.
# If it lists prefs the beta doesn't know, open an issue naming them, or
# update the open one when the list changes. If it lists none, close the
# open issue. Run from CI with GH_TOKEN set and the repo checked out.
#
# An issue rather than a pull request: a pref that disappears may have
# been renamed, moved to a policy or folded into another setting, and
# deciding which takes reading Firefox's source. Deleting the line would
# quietly drop the protection.
set -euo pipefail

lint="${1:?usage: $0 LINT_OUTPUT FIREFOX_VERSION}"
version="${2:?usage: $0 LINT_OUTPUT FIREFOX_VERSION}"
title="Firefox beta doesn't know some Muzzle prefs"
run_url="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-}"

# lint-prefs.py ends with a summary line. Without it the lint didn't run
# (say the extraction failed), and an empty list would wrongly close the
# issue.
grep -qE '^[0-9]+ file\(s\), [0-9]+ prefs, [0-9]+ problem\(s\)$' "$lint" || {
  echo "no lint summary in $lint; leaving the issue alone" >&2; exit 0; }

# "file name" for each pref, from lines like "/path/user.js:12: name: not
# found..." or "/path/user-overrides.example.js:30: example pref name not
# found...". Line numbers are left out so edits elsewhere in the file
# don't count as a change.
gone=$(grep 'not found in this Firefox build' "$lint" \
  | sed -E 's|^([^:]*/)?([^/:]+):[0-9]+: (example pref )?([^ :]+).*|\2 \4|' | LC_ALL=C sort -u || true)

existing=$(gh issue list --state open --search "in:title \"$title\"" \
  --json number,title --jq ".[] | select(.title == \"$title\") | .number" | head -n1)

if [ -z "$gone" ]; then
  if [ -n "$existing" ]; then
    gh issue close "$existing" --comment "Firefox beta $version knows every Muzzle pref again ([run]($run_url))."
  fi
  exit 0
fi

list=$(printf '%s\n' "$gone" | awk '{ printf "- `%s` in %s\n", $2, $1 }')
body=$(cat <<EOF
The weekly check found prefs that Firefox beta $version doesn't know:

<!-- prefs -->
$list
<!-- /prefs -->

The beta usually becomes the next release about four weeks later, and the
release check will then fail. For each pref, look in Firefox's source for
what replaced it (Searchfox and the bug that removed it are the quickest
way): a renamed pref, a policy or nothing at all. Then update \`user.js\`
and the CHANGELOG.

Last seen in [this run]($run_url). This issue is kept up to date by
\`tools/beta-issue.sh\` and closes itself when the beta knows every pref
again.
EOF
)

if [ -z "$existing" ]; then
  gh issue create --title "$title" --body "$body"
  exit 0
fi

old=$(gh issue view "$existing" --json body --jq .body \
  | sed -n '/<!-- prefs -->/,/<!-- \/prefs -->/p')
new=$(printf '%s\n' "$body" | sed -n '/<!-- prefs -->/,/<!-- \/prefs -->/p')
gh issue edit "$existing" --body "$body"
if [ "$old" != "$new" ]; then
  gh issue comment "$existing" --body "The list changed with Firefox beta $version:

$list"
fi
