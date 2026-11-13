#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Counts a declaration's uses across a built Lake project straight from its `.ilean` files, independently of
IDEiL's reader (Ideil/Project/Ilean.lean): the reference list Find All References must show.

    python3 -I scripts/ilean-refs.py <project> --top N          the root package's declarations used in the
                                                                most other modules (name, defining module,
                                                                files, uses)
    python3 -I scripts/ilean-refs.py <project> NAME...          every use (and the definition) of each
                                                                declaration: one `<file>:<line>` per line,
                                                                the file relative to the project, 1-based
    python3 -I scripts/ilean-refs.py --selftest

Only the root package's modules are read (`<project>/.lake/build/lib/lean`), the scope IDEiL uses for a
declaration of the project itself. A use is a reference's start; two on the same line count once per column.
Python, not Lean: a check from outside the app that must not share IDEiL's code.
"""
import json
import os
import sys


def ileans(root):
    """Yield (module name, .ilean path, source path) for every built module of the root package."""
    lib = os.path.join(root, ".lake", "build", "lib", "lean")
    for d, _, fs in os.walk(lib):
        for f in fs:
            if not f.endswith(".ilean"):
                continue
            p = os.path.join(d, f)
            rel = os.path.relpath(p, lib)[: -len(".ilean")]
            yield rel.replace(os.sep, "."), p, os.path.join(root, rel + ".lean")


def load(path):
    """The parsed JSON of an .ilean file (None when unreadable)."""
    try:
        with open(path, encoding="utf-8") as h:
            return json.load(h)
    except (OSError, ValueError):
        return None


def const_key(key):
    """(module, name) of a references key `{"c":{"m":…,"n":…}}`, None for a local variable."""
    k = json.loads(key)
    c = k.get("c")
    return (c["m"], c["n"]) if c else None


def table(root):
    """{(module, name): [(source, line0, col16, is_definition)]} over the root package's modules."""
    out = {}
    for _, p, src in ileans(root):
        data = load(p)
        if data is None:
            continue
        for key, info in data.get("references", {}).items():
            ident = const_key(key)
            if ident is None:
                continue
            rows = out.setdefault(ident, [])
            d = info.get("definition")
            if d:
                rows.append((src, d[0], d[1], True))
            for u in info.get("usages", []):
                rows.append((src, u[0], u[1], False))
    return out


def top(root, n):
    """Print the root package's declarations used in the most modules other than their own."""
    own = {m for m, _, _ in ileans(root)}
    t = table(root)
    scored = []
    for (m, name), rows in t.items():
        if m not in own:
            continue
        files = {r[0] for r in rows}
        scored.append((len(files), len(rows), name, m))
    for files, uses, name, m in sorted(scored, reverse=True)[:n]:
        print(f"{name}\t{m}\t{files} files\t{uses} uses")


def uses(root, names):
    """Print every use of each named declaration as `<file>:<line>` (relative, 1-based), sorted."""
    t = table(root)
    for name in names:
        rows = [r for (m, n), rs in t.items() if n == name for r in rs]
        if not rows:
            print(f"# {name}: not found", file=sys.stderr)
            continue
        seen = sorted({(os.path.relpath(r[0], root), r[1] + 1, r[2]) for r in rows})
        print(f"# {name}: {len(seen)} uses in {len({s[0] for s in seen})} files")
        for f, line, _ in seen:
            print(f"{f}:{line}")


def selftest():
    """Check const_key on both identifier forms; exit 0 when they hold."""
    assert const_key('{"c":{"m":"A.B","n":"A.f"}}') == ("A.B", "A.f")
    assert const_key('{"f":{"m":"A.B","i":"_uniq.1"}}') is None
    print("ilean-refs selftest ok")
    return 0


def main(argv):
    """Dispatch on the arguments (see the module docstring)."""
    if argv[:1] == ["--selftest"]:
        return selftest()
    if len(argv) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    root = argv[0]
    if argv[1] == "--top":
        top(root, int(argv[2]) if len(argv) > 2 else 10)
    else:
        uses(root, argv[1:])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
