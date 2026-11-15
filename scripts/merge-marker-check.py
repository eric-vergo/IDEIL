#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Merge-marker gate: no tracked text file holds the marker lines of an unresolved merge.

A merge that is committed with its conflict markers (`<<<<<<< `, `=======`, `>>>>>>> ` at the
start of a line) breaks the manual and ships wrong text. The check lists the tracked files with
`git ls-files`, skips binary files (a NUL byte in the first 8 KiB), and fails on a line that opens
a conflict (seven `<` and a space) or closes one (seven `>` and a space). The middle line of seven
`=` is not tested alone: a heading underline can look like it, and a conflict always has the two
others. The marker text is built from pieces so that this file does not hold a marker itself.

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing.

    merge-marker-check.py [--root DIR]  check; exit 0 when no marker is found, 1 otherwise
    merge-marker-check.py --selftest    plant a conflict in a scratch repository; exit 0 iff it is
                                        caught, a clean file passes and a binary file is skipped
"""
import os
import subprocess
import sys
import tempfile

OPEN = "<" * 7 + " "
CLOSE = ">" * 7 + " "


def tracked(root):
    """The tracked files of the repository at `root`, as paths relative to it."""
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], check=True,
                         capture_output=True).stdout
    return [p for p in out.decode("utf-8", "replace").split("\0") if p]


def scan(root):
    """Every `path:line` in a tracked text file of `root` that opens or closes a conflict."""
    hits = []
    for rel in tracked(root):
        path = os.path.join(root, rel)
        if os.path.islink(path) or not os.path.isfile(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        if b"\0" in data[:8192]:
            continue
        for i, line in enumerate(data.decode("utf-8", "replace").splitlines(), 1):
            if line.startswith(OPEN) or line.startswith(CLOSE):
                hits.append(f"{rel}:{i}: {line[:40]}")
    return hits


def selftest():
    """Plant a conflict, a clean file and a binary file in a scratch repository."""
    with tempfile.TemporaryDirectory(prefix="merge-marker-") as d:
        git = ["git", "-C", d]
        subprocess.run(git + ["init", "-q"], check=True)
        with open(os.path.join(d, "clean.md"), "w") as f:
            f.write("Title\n=======\ntext\n")
        with open(os.path.join(d, "blob.bin"), "wb") as f:
            f.write(b"\0" + (OPEN + "x\n").encode())
        subprocess.run(git + ["add", "."], check=True)
        if scan(d):
            print("selftest: a clean tree was reported")
            return 1
        with open(os.path.join(d, "bad.lean"), "w") as f:
            f.write(f"a\n{OPEN}HEAD\nb\n=======\nc\n{CLOSE}other\n")
        subprocess.run(git + ["add", "."], check=True)
        hits = scan(d)
        if len(hits) != 2 or not all(h.startswith("bad.lean:") for h in hits):
            print(f"selftest: a planted conflict gave {hits}")
            return 1
    print("selftest: ok")
    return 0


def main(argv):
    """Entry point: `--selftest`, or a check of `--root DIR` (default: the current folder)."""
    if argv[1:] == ["--selftest"]:
        return selftest()
    root = "."
    if len(argv) == 3 and argv[1] == "--root":
        root = argv[2]
    elif len(argv) != 1:
        print(__doc__)
        return 2
    hits = scan(root)
    for h in hits:
        print(h)
    print(f"merge markers: {len(hits)} found")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
