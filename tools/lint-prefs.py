#!/usr/bin/env python3
"""Lint Muzzle's pref files.

    python3 tools/lint-prefs.py [--known known-prefs.txt] [FILE ...]

Checks user.js (and any other files given):
  - every line is a comment, blank, or a well-formed user_pref call
  - every pref has a comment above it saying what it does
  - no pref is set twice
  - nothing touches site isolation, the sandbox, Safe Browsing or updates
  - with --known (from extract-pref-names.sh): every pref exists in that
    Firefox build

Commented-out user_pref lines in user-overrides.example.js are checked
against --known too, so the examples don't rot.
"""

import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from userjs import ParseError, parse_user_js  # noqa: E402

# Muzzle promises never to weaken these.
FORBIDDEN = [
    (re.compile(r"^fission\."), "site isolation"),
    (re.compile(r"^security\.sandbox\."), "the sandbox"),
    (re.compile(r"^browser\.safebrowsing\."), "Safe Browsing"),
    (re.compile(r"^app\.update\."), "updates"),
    (re.compile(r"^extensions\.update\."), "add-on updates"),
    (re.compile(r"^browser\.tabs\.remote\.autostart"), "multi-process tabs"),
    (re.compile(r"^security\.(ssl|tls|OCSP|pki|cert)"), "TLS and certificate checks"),
]

COMMENTED_PREF = re.compile(r'^\s*//\s*user_pref\(\s*"([^"]+)"')


def forbidden(name):
    for rx, what in FORBIDDEN:
        if rx.search(name):
            return what
    return None


def lint_file(path, known, need_comments):
    errors = []
    text = open(path).read()
    try:
        prefs = parse_user_js(text, strict=True)
    except ParseError as e:
        return [f"{path}: {e}"], 0

    seen = {}
    for p in prefs:
        where = f"{path}:{p.line}: {p.name}"
        if p.name in seen:
            errors.append(f"{where}: already set on line {seen[p.name]}")
        seen[p.name] = p.line
        what = forbidden(p.name)
        if what:
            errors.append(f"{where}: touches {what}, which Muzzle never changes")
        if need_comments and len(p.comment) < 20:
            errors.append(f"{where}: needs a comment saying what it does and what it costs")
        if known is not None and p.name not in known:
            errors.append(f"{where}: not found in this Firefox build (dead or misspelled?)")

    for i, line in enumerate(text.splitlines(), 1):
        if "MEMORY_SECTION" in line:
            errors.append(f"{path}:{i}: placeholder left in the file")
        m = COMMENTED_PREF.match(line)
        if m and known is not None and m.group(1) not in known:
            errors.append(f"{path}:{i}: example pref {m.group(1)} not found in this Firefox build")
    return errors, len(prefs)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="*")
    ap.add_argument("--known", help="pref names from extract-pref-names.sh")
    a = ap.parse_args()

    known = None
    if a.known:
        known = {l.strip() for l in open(a.known) if l.strip()}
        if len(known) < 1000:
            sys.exit(f"{a.known} has only {len(known)} names; extraction probably failed")

    files = a.files or [os.path.join(ROOT, "user.js"),
                        os.path.join(ROOT, "user-overrides.example.js")]
    errors, n = [], 0
    for f in files:
        need_comments = os.path.basename(f) == "user.js"
        errs, count = lint_file(f, known, need_comments)
        errors += errs
        n += count

    for e in errors:
        print(e)
    print(f"{len(files)} file(s), {n} prefs, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
