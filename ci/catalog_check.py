#!/usr/bin/env python3
"""Static consistency checks for the tool catalog inside ./redforge (no execution, no network).

Catches the mistakes that are easy to make when adding/removing a tool:
a key with no installer, a tool that no category lists, a toolset entry that
points at a tool that no longer exists, docs that fell out of step, ...

Usage: ci/catalog_check.py [path-to-redforge]      exit 0 = ok, 1 = problems
"""
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
script = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "redforge"
src = script.read_text()
problems = []


def bad(msg):
    problems.append(msg)


# Tools that are one-shot actions, not installs: no TOOL_CHECK by design.
ACTIONS = {"system_update", "disable_power_mgmt"}

names = re.findall(r'^TOOL_NAME\[(\w+)\]="', src, re.M)
descs = set(re.findall(r'^TOOL_DESC\[(\w+)\]="', src, re.M))
checks = set(re.findall(r'^TOOL_CHECK\[(\w+)\]="', src, re.M))
funcs = set(re.findall(r"^install_(\w+)\(\) \{", src, re.M))

dupes = {k for k in names if names.count(k) > 1}
for k in sorted(dupes):
    bad(f"TOOL_NAME[{k}] is defined more than once")
keys = set(names)

for k in sorted(keys):
    if k not in descs:
        bad(f"{k}: no TOOL_DESC")
    if k not in funcs:
        bad(f"{k}: no install_{k}() function")
    if k not in checks and k not in ACTIONS:
        bad(f"{k}: no TOOL_CHECK (add one, or list it in ACTIONS if it is a one-shot action)")
for k in sorted(funcs - keys - {"tool", "category", "everything"}):
    bad(f"install_{k}() has no TOOL_NAME entry (orphaned installer)")
for k in sorted((descs | checks) - keys):
    bad(f"{k}: has TOOL_DESC/TOOL_CHECK but no TOOL_NAME")

# categories
m = re.search(r"declare -A CATEGORY_TOOLS=\((.*?)\n\)", src, re.S)
cat_tools = {c: v.split() for c, v in re.findall(r'\[(\w+)\]="([^"]*)"', m.group(1))} if m else {}
if not cat_tools:
    bad("could not parse CATEGORY_TOOLS")
listed = [k for v in cat_tools.values() for k in v]
for k in sorted(set(listed)):
    if listed.count(k) > 1:
        bad(f"{k}: listed in more than one category")
    if k not in keys:
        bad(f"CATEGORY_TOOLS lists '{k}' but no TOOL_NAME[{k}] exists")
for k in sorted(keys - set(listed)):
    bad(f"{k}: defined but not in any category (users can never reach it)")

key_line = re.search(r"CATEGORY_KEYS=\(([^)]*)\)", src)
if key_line:
    ck = key_line.group(1).split()
    if set(ck) != set(cat_tools):
        bad(f"CATEGORY_KEYS {sorted(set(ck) ^ set(cat_tools))} disagree with CATEGORY_TOOLS")
    labels = set(re.findall(r'^\s*\[(\w+)\]="[^"]+"$', src[src.index("declare -A CATEGORY_LABEL"):], re.M)) if "declare -A CATEGORY_LABEL" in src else set()
    for c in ck:
        if labels and c not in labels:
            bad(f"category '{c}' has no CATEGORY_LABEL")

# bundles that reference tool keys
for var in ("NEWVM_TOOLS", "DEFAULT_MY_TOOLSET"):
    mm = re.search(rf'^{var}="([^"]*)"', src, re.M)
    if not mm:
        bad(f"{var} not found")
        continue
    toks = mm.group(1).replace("\\\n", " ").split()
    for t in toks:
        if t not in keys:
            bad(f"{var} references unknown tool '{t}'")
    if len(toks) != len(set(toks)):
        bad(f"{var} has duplicate entries")

# every tool should have a row in the documentation catalog table
doc = (root / "DOCUMENTATION.md")
if doc.exists():
    text = doc.read_text()
    for k in sorted(keys - ACTIONS):
        if f"`{k}`" not in text:
            bad(f"DOCUMENTATION.md never mentions `{k}`")

# descriptions: one line, not empty
for k, d in re.findall(r'^TOOL_DESC\[(\w+)\]="([^"]*)"', src, re.M):
    if len(d.strip()) < 10:
        bad(f"{k}: TOOL_DESC is too short to be useful")

if problems:
    print(f"catalog_check: {len(problems)} problem(s)")
    for p in problems:
        print(f"  - {p}")
    sys.exit(1)
print(f"catalog_check: ok ({len(keys)} tools, {len(cat_tools)} categories)")
