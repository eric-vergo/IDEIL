#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Build-time generator for Ideil/Lang/AbbrevTable.lean from vscode-lean4's abbreviations.json.

    python3 -I scripts/gen-abbrev.py <abbreviations.json> > Ideil/Lang/AbbrevTable.lean
    python3 -I scripts/gen-abbrev.py --check <abbreviations.json> <AbbrevTable.lean>

The table is sorted by key (keys carry no leading backslash; Python's str order is codepoint order,
the same as Lean's `String` order). `$CURSOR` in a value is removed and becomes the cursor offset
(in codepoints from the start of the value). The entries are split into CHUNKS array literals
concatenated once, which keeps elaboration fast. `--check` exits 1 when the Lean file differs from
what this script would generate; scripts/qa.sh runs it as the `abbrev-sync` stage. A developer tool,
never shipped in the app. Python because it reads a third-party JSON file and writes text, and the
standard library does that without a build step.
"""
import json
import sys

CHUNKS = 4
CURSOR = "$CURSOR"

HEADER = """\
/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Unicode abbreviation table (generated; do not edit)

`python3 -I scripts/gen-abbrev.py vendor/vscode-lean4-abbreviations.json` generates this file.
The `abbrev-sync` stage of `scripts/qa.sh` checks that it is current.

The data comes from leanprover/vscode-lean4, `lean4-unicode-input/src/abbreviations.json`
(Copyright the vscode-lean4 contributors), licensed under the Apache License, Version 2.0. See
`docs/THIRD-PARTY.md` for the source commit and the notice. Changes: the generator converts the
data to Lean, sorts it, and replaces `$CURSOR` with a cursor offset.

Each entry is `(key, value, cursorOffset?)`. The keys do not include the leading backslash.
-/

namespace Ideil.Lang.Abbrev
"""


def lean_str(s):
    """The Lean string literal for `s`: quotes, backslashes, newlines and control characters (below
    0x20 and 0x7F-0x9F) escaped, everything else kept.
    """
    out = ['"']
    for c in s:
        if c == "\\":
            out.append("\\\\")
        elif c == '"':
            out.append('\\"')
        elif c == "\n":
            out.append("\\n")
        elif ord(c) < 0x20 or 0x7F <= ord(c) <= 0x9F:  # fixed rule: no unicodedata version drift
            out.append("\\u%04X" % ord(c))
        else:
            out.append(c)
    out.append('"')
    return "".join(out)


def entries(path):
    """The sorted rows (key, value, cursor offset or None) of the JSON file `path`, with `$CURSOR`
    removed from the value; exits with a message on a bad entry.
    """
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    rows = []
    for key in sorted(data):
        val = data[key]
        if not isinstance(val, str) or key == "":
            raise SystemExit("gen-abbrev: bad entry %r" % (key,))
        n = val.count(CURSOR)
        if n > 1:
            raise SystemExit("gen-abbrev: more than one $CURSOR in %r" % (key,))
        off = None
        if n == 1:
            off = val.index(CURSOR)
            val = val.replace(CURSOR, "")
        rows.append((key, val, off))
    return rows


def generate(path):
    """The full text of the Lean source file for the abbreviation JSON at `path`."""
    rows = entries(path)
    out = [HEADER]
    size = (len(rows) + CHUNKS - 1) // CHUNKS
    for i in range(CHUNKS):
        part = rows[i * size:(i + 1) * size]
        out.append("private def c%d : Array (String × String × Option Nat) := #[" % i)
        lines = []
        for k, v, off in part:
            o = "none" if off is None else "some %d" % off
            lines.append("  (%s, %s, %s)" % (lean_str(k), lean_str(v), o))
        out.append(",\n".join(lines))
        out.append("]\n")
    out.append("/-- All %d abbreviations, sorted by key. -/" % len(rows))
    out.append("def table : Array (String × String × Option Nat) := "
               + " ++ ".join("c%d" % i for i in range(CHUNKS)))
    out.append("")
    out.append("end Ideil.Lang.Abbrev")
    return "\n".join(out) + "\n"


def main(argv):
    """Command-line entry: generate to stdout, or with `--check` compare against an existing Lean
    file; returns the exit status (0 ok, 1 stale, 2 usage).
    """
    if len(argv) == 4 and argv[1] == "--check":
        want = generate(argv[2])
        try:
            with open(argv[3], encoding="utf-8") as f:
                have = f.read()
        except OSError as e:
            print("abbrev-sync: cannot read %s: %s" % (argv[3], e), file=sys.stderr)
            return 1
        if have != want:
            print("abbrev-sync: %s is stale; regenerate with\n  python3 -I scripts/gen-abbrev.py "
                  "%s > %s" % (argv[3], argv[2], argv[3]), file=sys.stderr)
            return 1
        print("abbrev-sync: %s up to date (%d entries)" % (argv[3], len(entries(argv[2]))))
        return 0
    if len(argv) == 2:
        sys.stdout.write(generate(argv[1]))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
