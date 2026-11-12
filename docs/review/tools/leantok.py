#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Proof helper for layout-only edits of Lean files: a token reduction that two layouts of the same
program share.

    python3 -I docs/review/tools/leantok.py FILE...                 # one reduced line per file
    python3 -I docs/review/tools/leantok.py --compare OLD NEW       # exit 0 iff the reductions agree
    python3 -I docs/review/tools/leantok.py --compare-rev REV FILE...  # each FILE against its text at REV

The reduction drops comments (`--` and nested `/- -/`, docstrings included), collapses every run of
whitespace in code to one space, and keeps string literals verbatim with their string gaps resolved
(a backslash at a line's end and the next line's leading whitespace are dropped, as Lean does), so a
literal split with gaps reduces to the literal on one line. Inside an `s!`, `m!` or `f!` literal the
`{…}` holes are reduced as code, so re-indenting a hole's expression or splitting the literal at a
gap leaves the reduction unchanged. Two files with the same reduction differ only in comments and
layout; a changed character of any string's value changes the reduction.

Run by hand from the repository root, never shipped in the app. Python because it is plain text
processing that must run without building anything.
"""
import subprocess
import sys


def reduce(src):
    """The reduced form of the Lean source text `src`, as one line ending in a newline."""
    n = len(src)

    def string(i, interp):
        """The literal starting at the quote `src[i]`, gaps resolved, and the index after it."""
        buf = ['"']
        j = i + 1
        while j < n and src[j] != '"':
            c = src[j]
            if c == '\\':
                if j + 1 < n and src[j + 1] == '\n':
                    # A string gap: the newline and the next line's leading whitespace vanish.
                    j += 2
                    while j < n and src[j] in ' \t\r\n':
                        j += 1
                    continue
                buf.append(src[j:j + 2])
                j += 2
                continue
            if interp and c == '{':
                sub = []
                j = code(j + 1, sub, stop='}')
                buf.append('{' + ''.join(sub).strip() + '}')
                continue
            buf.append(c)
            j += 1
        buf.append('"')
        return ''.join(buf), j + 1

    def code(i, acc, stop=None):
        """Reduce code from `src[i]` into `acc` up to the unmatched `stop` brace (or the end);
        the index after it."""
        depth = 0
        sp = False

        def em(t):
            """Append the token `t`, after one space if whitespace or a comment came before."""
            nonlocal sp
            if sp and acc:
                acc.append(' ')
            sp = False
            acc.append(t)

        while i < n:
            c = src[i]
            if stop and c == '{':
                depth += 1
            if stop and c == '}':
                if depth == 0:
                    return i + 1
                depth -= 1
            if src.startswith('--', i):
                j = src.find('\n', i)
                i = n if j < 0 else j
                sp = True
                continue
            if src.startswith('/-', i):
                d, j = 1, i + 2
                while j < n and d:
                    if src.startswith('/-', j):
                        d += 1
                        j += 2
                    elif src.startswith('-/', j):
                        d -= 1
                        j += 2
                    else:
                        j += 1
                i = j
                sp = True
                continue
            if c in ' \t\r\n':
                sp = True
                i += 1
                continue
            if c == '"':
                interp = i >= 2 and src[i - 2:i] in ('s!', 'm!', 'f!')
                t, i = string(i, interp)
                em(t)
                continue
            # A character literal ('"', '\n', '{'), so its quote or brace is not read as code.
            if c == "'" and i + 2 < n and (src[i + 2] == "'" or
                                           (src[i + 1] == '\\' and "'" in src[i + 2:i + 12])):
                j = src.index("'", i + 2) if src[i + 1] == '\\' else i + 2
                em(src[i:j + 1])
                i = j + 1
                continue
            em(c)
            i += 1
        return i

    acc = []
    code(0, acc)
    return ''.join(acc) + "\n"


def read(path):
    """The text of the file at `path`."""
    with open(path, encoding='utf-8') as f:
        return f.read()


def at_rev(rev, path):
    """The text of `path` at the git revision `rev` (empty when it did not exist there)."""
    r = subprocess.run(['git', 'show', f'{rev}:{path}'], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ''


def main(argv):
    """Command-line entry: print reductions, or compare and report per file; the exit status."""
    if argv[:1] == ['--compare'] and len(argv) == 3:
        same = reduce(read(argv[1])) == reduce(read(argv[2]))
        print('tokens identical' if same else 'TOKEN DIFF')
        return 0 if same else 1
    if argv[:1] == ['--compare-rev'] and len(argv) >= 3:
        bad = 0
        for p in argv[2:]:
            if reduce(at_rev(argv[1], p)) != reduce(read(p)):
                print(f'TOKEN DIFF: {p}')
                bad += 1
        print(f'tokens: {len(argv) - 2 - bad} of {len(argv) - 2} identical')
        return 1 if bad else 0
    for p in argv:
        sys.stdout.write(reduce(read(p)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
