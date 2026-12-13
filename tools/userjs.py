"""Parse a user.js file into (name, value, line, comment) records.

Shared by lint-prefs.py and the bench tools. Standard library only.
"""

import json
import re
from dataclasses import dataclass

PREF_RE = re.compile(
    r'^user_pref\(\s*"(?P<name>[^"]+)"\s*,\s*(?P<value>.+?)\s*\);\s*(?://.*)?$'
)


@dataclass
class Pref:
    name: str
    value: object
    line: int
    comment: str  # the comment block directly above, joined


class ParseError(Exception):
    pass


def parse_value(raw):
    if raw in ("true", "false"):
        return raw == "true"
    if re.fullmatch(r"-?\d+", raw):
        return int(raw)
    if raw.startswith('"') and raw.endswith('"'):
        return json.loads(raw)
    raise ParseError(f"unsupported value {raw!r}")


def parse_user_js(text, strict=False):
    """Return the list of Prefs. With strict=True, raise on any line that
    is not a comment, blank, or a well-formed user_pref call."""
    prefs, comment, in_block = [], [], False
    for i, line in enumerate(text.splitlines(), 1):
        s = line.strip()
        if in_block:
            if "*/" in s:
                in_block = False
            continue
        if s.startswith("/*"):
            in_block = "*/" not in s
            comment = []
            continue
        if not s:
            # A blank line ends a comment block, except between grouped
            # user_pref lines that share one comment.
            if not (prefs and prefs[-1].line == i - 1):
                comment = []
            continue
        if s.startswith("//"):
            if prefs and prefs[-1].line == i - 1:
                comment = []
            comment.append(s[2:].strip())
            continue
        m = PREF_RE.match(s)
        if not m:
            if strict:
                raise ParseError(f"line {i}: not a user_pref line: {s}")
            continue
        try:
            value = parse_value(m.group("value"))
        except ParseError as e:
            raise ParseError(f"line {i}: {e}") from None
        prefs.append(Pref(m.group("name"), value, i, " ".join(comment)))
    return prefs
