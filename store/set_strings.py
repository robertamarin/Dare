"""Sets interface strings in Dare/Content/en/strings.json.

Usage: python store/set_strings.py changes.json
Keys that exist get the new text in place; new keys go at the end. Line endings and
order are kept so the diff stays small. Dashes are refused, per the house style.
"""
import json
import re
import sys

PATH = "Dare/Content/en/strings.json"

changes = json.load(open(sys.argv[1], encoding="utf-8"))
raw = open(PATH, encoding="utf-8", newline="").read()
newline = "\r\n" if "\r\n" in raw else "\n"
for key, value in changes.items():
    if "\u2014" in value or "\u2013" in value or " - " in value or "--" in value:
        sys.exit("dash in " + key)
existing = json.loads(raw)
added = []
for key, value in changes.items():
    line = "  " + json.dumps(key) + ": " + json.dumps(value, ensure_ascii=False)
    if key in existing:
        pattern = re.compile(r"^  " + re.escape(json.dumps(key)) + r": [^\r\n]*?(,?)(\r?)$", re.M)
        raw, n = pattern.subn(lambda m: line + m.group(1) + m.group(2), raw, count=1)
        assert n == 1, key
    else:
        added.append(line)
if added:
    end = raw.rstrip().rfind("}")
    body = raw[:end].rstrip()
    raw = body + "," + newline + ("," + newline).join(added) + newline + "}" + newline
json.loads(raw)
open(PATH, "w", encoding="utf-8", newline="").write(raw)
print(len(changes) - len(added), "changed,", len(added), "added")
