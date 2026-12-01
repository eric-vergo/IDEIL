#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Build-time generator for Ideil/UI/Codicon.lean (codicon name to code point) from codicon.css.

    python3 -I scripts/gen-codicons.py vendor/codicons/codicon.css > Ideil/UI/Codicon.lean

The Lean file holds every `codicon-<name>` rule of the stylesheet with its code point, a lookup
function, and constants for the icons the UI uses (CONSTS). A developer tool, never shipped in the
app. Python because it reads a third-party CSS file and writes text, and the standard library does
that without a build step.
"""
import re
import sys

VERSION = "0.0.46-24"
CHUNK = 100
CONSTS = [
    ("gitBranch", "git-branch"), ("error", "error"), ("warning", "warning"),
    ("check", "check"), ("close", "close"), ("bell", "bell"), ("book", "book"),
    ("gear", "gear"), ("chevronRight", "chevron-right"),
    ("chevronDown", "chevron-down"), ("files", "files"), ("search", "search"),
    ("sourceControl", "source-control"), ("circleFilled", "circle-filled"),
]


def main():
    """Read the CSS named by the first argument, check that the names are unique and the needed
    icons exist, and write the Lean source to stdout.
    """
    css = open(sys.argv[1], encoding="utf-8").read()
    rx = re.compile(r'\.codicon-([A-Za-z0-9-]+):before\s*\{\s*content:\s*"\\([0-9a-fA-F]+)"\s*\}')
    entries = [(m.group(1), int(m.group(2), 16)) for m in rx.finditer(css)]
    if not entries:
        sys.exit("no codicon rules found")
    names = [n for n, _ in entries]
    if len(set(names)) != len(names):
        sys.exit("duplicate names in CSS")
    d = dict(entries)
    for _, n in CONSTS + [("", "question")]:
        if n not in d:
            sys.exit("missing codicon: " + n)

    out = []
    w = out.append
    w("/-")
    w("Released under Apache 2.0 license as described in the file LICENSE.")
    w("Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)")
    w("-/")
    w("")
    w("/-!")
    w("# Codicons name \u2192 code point (generated; do not edit)")
    w("")
    w("The code point of each icon of the Codicons font (`vendor/codicons/codicon.ttf`), by its CSS")
    w("name, for the icons of the pixel chrome (`Ideil.UI.PxChrome`, `Ideil.UI.PxCrumbs`).")
    w("")
    w("`python3 -I scripts/gen-codicons.py vendor/codicons/codicon.css` generates this file from")
    w(f"`vendor/codicons/codicon.css` (@vscode/codicons {VERSION}). To generate it again, run the")
    w("same command. See `docs/THIRD-PARTY.md`.")
    w("")
    w("## Main definitions")
    w("")
    w("* `table`: each `codicon-<name>` rule with its code point, in CSS order.")
    w("* `cp?`, `cp`: the code point of a name (`cp` gives that of `question` for an unknown name).")
    w("* `gitBranch` \u2026 `circleFilled`: the code points that the UI names directly.")
    w("")
    w("## Implementation notes")
    w("")
    w(f"The table is written as `private` arrays of {CHUNK} entries each (`table0`, \u2026), joined")
    w("by `++`. The generator wraps their rows at 100 columns.")
    w("")
    w("Codicons \u00a9 Microsoft Corporation, CC BY 4.0, https://github.com/microsoft/vscode-codicons")
    w("-/")
    w("namespace Ideil.UI.Codicon")
    w("")
    chunks = [entries[i:i + CHUNK] for i in range(0, len(entries), CHUNK)]
    for ci, ch in enumerate(chunks):
        w(f"private def table{ci} : Array (String \u00d7 Nat) := #[")
        lines, cur = [], "  "
        for n, c in ch:
            item = f'("{n}", 0x{c:04x}), '
            # the row ends with `item` minus its trailing space; keep it within 100 columns
            if len(cur) + len(item) - 1 > 100:
                lines.append(cur.rstrip())
                cur = "  "
            cur += item
        lines.append(cur.rstrip().rstrip(","))
        out.extend(lines)
        w("  ]")
        w("")
    w("/-- Each `codicon-<name>` of the CSS with its code point (aliases included), in CSS")
    w("order. -/")
    w("def table : Array (String \u00d7 Nat) :=")
    w("  " + " ++ ".join(f"table{i}" for i in range(len(chunks))))
    w("")
    w("/-- The code point of `name` (`none`: unknown). -/")
    w("def cp? (name : String) : Option Nat := (table.find? (\u00b7.1 == name)).map (\u00b7.2)")
    w("")
    w(f"/-- The code point of `name`, or that of `question` (0x{d['question']:04x}) when unknown. -/")
    w(f"def cp (name : String) : Nat := (cp? name).getD 0x{d['question']:04x}")
    w("")
    for cn, n in CONSTS:
        w(f"/-- The code point of `{n}`. -/")
        w(f"def {cn} : Nat := 0x{d[n]:04x}")
    w("")
    w("end Ideil.UI.Codicon")
    sys.stdout.write("\n".join(out) + "\n")


main()
