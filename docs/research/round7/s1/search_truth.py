# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Research probe (round 7, S1 scale test): the ground truth for IDEiL's Find in Files.

    python3 -I docs/research/round7/s1/search_truth.py <root> <mode> <query> [<mode> <query> ...]

Walks <root> with the rules of `Ideil.Project.Tree.walk` and `Ideil.Project.Search.textLines?` (skips
the names .lake, .git, node_modules, .DS_Store; files ending in .ideil-recover, .olean, .ilean, .o,
.icns; at most 12 directory levels; files over 2,000,000 bytes, with a NUL byte in the first 8 KiB or
not valid UTF-8) and counts the non-overlapping matches of each query, one line per query:
`<mode> <query> hits <n> files <n> first <path> <n>`. Modes: `plain` (smart case: case-insensitive
when the query has no upper-case letter), `word` (plain, whole words), `regex` (Python's `re`, smart
case as plain). Python, not Lean: an independent implementation is the point of a ground truth, run
by hand from outside the app.
"""
import os
import re
import sys

IGNORED = {".lake", ".git", "node_modules", ".DS_Store"}
HIDDEN = (".ideil-recover", ".olean", ".ilean", ".o", ".icns")


def walk(root):
    """The files under root as relative paths, with Tree.walk's skip rules."""
    out = []

    def go(d, rel, depth):
        """Collect the files of directory d (relative path rel) at this depth, then its subdirectories."""
        if depth > 12:
            return
        try:
            names = sorted(os.listdir(d))
        except OSError:
            return
        dirs = []
        for n in names:
            if n in IGNORED:
                continue
            r = n if not rel else rel + "/" + n
            if os.path.isdir(os.path.join(d, n)):
                dirs.append(n)
            elif not n.lower().endswith(HIDDEN):
                out.append(r)
        for n in dirs:
            go(os.path.join(d, n), n if not rel else rel + "/" + n, depth + 1)

    go(root, "", 0)
    return sorted(out)


def lines_of(path):
    """The file's lines, or None when Search would skip it (too big, binary, not UTF-8)."""
    try:
        if os.path.getsize(path) > 2_000_000:
            return None
        b = open(path, "rb").read()
    except OSError:
        return None
    if b"\0" in b[:8192]:
        return None
    try:
        t = b.decode("utf-8")
    except UnicodeDecodeError:
        return None
    return t.replace("\r\n", "\n").split("\n")


def pattern(mode, q):
    """The compiled pattern of a query in a mode, smart case."""
    flags = 0 if any(c.isupper() for c in q) else re.IGNORECASE
    if mode == "regex":
        return re.compile(q, flags)
    p = re.escape(q)
    if mode == "word":
        p = r"(?<![\w'])" + p + r"(?![\w'])"
    return re.compile(p, flags)


def main():
    """Count every (mode, query) pair of the command line over the walked files and print them."""
    root = sys.argv[1]
    pairs = list(zip(sys.argv[2::2], sys.argv[3::2]))
    files = [(r, lines_of(os.path.join(root, r))) for r in walk(root)]
    for mode, q in pairs:
        pat = pattern(mode, q)
        total, nfiles, first = 0, 0, None
        for r, ls in files:
            if ls is None:
                continue
            n = sum(len(pat.findall(l)) if pat.groups == 0 else len(list(pat.finditer(l))) for l in ls)
            if n:
                total += n
                nfiles += 1
                if first is None:
                    first = (r, n)
        print(mode, q, "hits", total, "files", nfiles, "first", *(first or ("-", 0)))


if __name__ == "__main__":
    main()
