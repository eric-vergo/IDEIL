#!/usr/bin/env python3
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Review helper: declaration index, dead-code candidates and clone finder for IDEiL's Lean sources.

Reads only; writes nothing but standard output. Run by hand from the repository root, never shipped
in the app. Python because it is text and regular-expression processing over the tracked `.lean`
files with the standard library, with no build needed.

    python3 -I docs/review/tools/leandefs.py dead      # production decls with no use outside their body
    python3 -I docs/review/tools/leandefs.py dupnames  # short names defined in more than one file
    python3 -I docs/review/tools/leandefs.py dupbodies # decls whose normalised bodies are identical
    python3 -I docs/review/tools/leandefs.py clones [N]  # N-line windows (default 6) repeated in 2+ places

Method (deliberately conservative: a name counts as used when its *short* name occurs as a token
anywhere outside the declaration's own text, so a dead `foo` that shares its name with a live `foo`
elsewhere is not reported):

* files: `git ls-files '*.lean'`; production = `Ideil/ IdeilGui/ IdeilNative/ IdeilSys/` and the
  root files `EngineMain.lean Main.lean Ideil.lean IdeilGui.lean IdeilNative.lean`; tests =
  `LeanTests/ tests/ native-test/ rt-test/`; manual = `manual/` (docstring references).
* comments (`--`, nested `/- -/`) and string literals are blanked before tokenising (except the
  `{…}` interpolations), so a name quoted in prose or a docstring does not keep it alive;
  `{docstring X}` in `manual/` is counted separately as "manual" use.
* a declaration runs from its header line to the next line at column 0 that starts a new command.
* excluded from `dead`: `instance`, `main`, anything carrying `@[export …]`, `@[extern …]`,
  `@[simp]`, `@[macro …]`, `@[command_elab …]`, `@[implemented_by …]` targets, `theorem`s
  (proof hygiene, not code), and `structure`/`inductive` names used only through `deriving`.
* tokens: identifiers split at `.`, so `PxScroll.bgOf` and `x.bgOf` both count for `bgOf`.
  Constructor and field names are not indexed (only declaration heads are).
"""
import re
import subprocess
import sys
import hashlib
from collections import defaultdict

PROD_DIRS = ("Ideil/", "IdeilGui/", "IdeilNative/", "IdeilSys/")
PROD_ROOTS = {"EngineMain.lean", "Main.lean", "Ideil.lean", "IdeilGui.lean", "IdeilNative.lean"}
TEST_DIRS = ("LeanTests/", "tests/", "native-test/", "rt-test/")

DECL_KW = r"(?:def|abbrev|theorem|lemma|structure|class|inductive|instance|opaque|axiom|macro|syntax|notation|elab)"
MODS = r"(?:(?:private|protected|noncomputable|partial|unsafe|nonrec|scoped|local)\s+)*"
HEAD_RE = re.compile(r"^((?:@\[[^\]]*\]\s*)*)" + MODS + r"(" + DECL_KW + r")\b\s*([^\s:(\[{]*)")
CMD_START = re.compile(r"^(?:@\[|/--|/-!|--|namespace|end\b|section|open|variable|set_option|import|"
                       r"(?:private |protected |noncomputable |partial |unsafe |nonrec |scoped |local )*"
                       + DECL_KW + r"\b|mutual|deriving|attribute|#|initialization|builtin_initialize|initialize)")
TOKEN_RE = re.compile(r"[A-Za-z_α-ωΑ-Ω][A-Za-z0-9_'!?α-ωΑ-Ω]*")


def files():
    """The tracked `.lean` files, from `git ls-files` run in the current directory."""
    out = subprocess.run(["git", "ls-files", "*.lean"], capture_output=True, text=True, check=True).stdout
    return [f for f in out.split("\n") if f]


def kind(f):
    """The class of the file path `f`: `prod`, `test`, `manual` or `other`."""
    if f.startswith(PROD_DIRS) or f in PROD_ROOTS:
        return "prod"
    if f.startswith(TEST_DIRS):
        return "test"
    if f.startswith("manual/"):
        return "manual"
    return "other"


def blank(text):
    """Blank comments and string/char literals, keeping line structure and columns."""
    out = []
    i, n, depth = 0, len(text), 0
    while i < n:
        c = text[i]
        if depth > 0:
            if text.startswith("/-", i):
                depth += 1; out.append("  "); i += 2; continue
            if text.startswith("-/", i):
                depth -= 1; out.append("  "); i += 2; continue
            out.append("\n" if c == "\n" else " "); i += 1; continue
        if text.startswith("/-", i):
            depth = 1; out.append("  "); i += 2; continue
        if text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i)); i = j; continue
        if c == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            seg = text[i:j + 1]
            # keep `{…}` (interpolation in `s!"…"`/`m!"…"`): names used there are real uses
            body, lvl = [], 0
            for ch in seg[1:-1]:
                if ch == "{":
                    lvl += 1
                if lvl > 0 or ch == "\n":
                    body.append(ch)
                else:
                    body.append(" ")
                if ch == "}" and lvl > 0:
                    lvl -= 1
            out.append('"' + "".join(body) + '"' if len(seg) >= 2 else seg)
            i = j + 1; continue
        if c == "'" and i + 2 < n and (text[i + 2] == "'" or (text[i + 1] == "\\" and i + 3 < n and text[i + 3] == "'")):
            # char literal 'x' or '\n' (identifiers may contain ' so require a non-ident char before)
            if i == 0 or not (text[i - 1].isalnum() or text[i - 1] in "_'!?"):
                j = i + 2 if text[i + 2] == "'" else i + 3
                out.append(" " * (j - i + 1)); i = j + 1; continue
        out.append(c); i += 1
    return "".join(out)


class Decl:
    __slots__ = ("file", "line", "end", "kw", "name", "short", "attrs", "mods", "text", "ns")


def parse(path, raw):
    """The declarations of the Lean file `path` with text `raw` (file, line, end line, keyword,
    name, attributes, modifiers, namespace and body text), and its comment- and string-blanked
    lines.
    """
    lines = blank(raw).split("\n")
    rawlines = raw.split("\n")
    decls, ns = [], []
    starts = []
    pending_attr = ""
    for i, l in enumerate(lines):
        rl = rawlines[i]
        m = re.match(r"^namespace\s+(\S+)", l)
        if m:
            ns.append(m.group(1)); continue
        m = re.match(r"^end\s+(\S+)", l)
        if m and ns and ns[-1] == m.group(1):
            ns.pop(); continue
        if re.match(r"^@\[[^\]]*\]\s*$", rl):
            pending_attr += rl; continue
        m = HEAD_RE.match(rl if rl.startswith("@[") else l)
        if m and not l.startswith(" "):
            d = Decl()
            d.file, d.line, d.kw = path, i + 1, m.group(2)
            d.attrs = pending_attr + m.group(1)
            d.mods = rl[:rl.find(m.group(2))]
            d.name = m.group(3)
            d.short = d.name.split(".")[-1].strip("«»") if d.name else ""
            d.ns = ".".join(ns)
            decls.append(d)
            starts.append(i)
        if l.strip() and not l.startswith(" ") and not re.match(r"^@\[[^\]]*\]\s*$", rl):
            pending_attr = ""
    # ends: next column-0 command start after the header
    cmd_lines = [i for i, l in enumerate(rawlines) if l and not l[0].isspace() and CMD_START.match(l)]
    for d in decls:
        nxt = [c for c in cmd_lines if c > d.line - 1]
        # skip doc comment of the next decl: it starts a command too
        d.end = (nxt[0] if nxt else len(lines))
        d.text = "\n".join(lines[d.line - 1:d.end])
    return decls, lines


def main():
    """Command-line entry: index every tracked file, then run the mode named by the first argument
    (default `dead`).
    """
    mode = sys.argv[1] if len(sys.argv) > 1 else "dead"
    fs = files()
    blanked, decls = {}, []
    raw = {}
    for f in fs:
        try:
            t = open(f, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            continue
        raw[f] = t
        ds, ls = parse(f, t)
        blanked[f] = ls
        decls += ds
    if mode == "dead":
        dead(fs, raw, blanked, decls)
    elif mode == "dupnames":
        dupnames(decls)
    elif mode == "dupbodies":
        dupbodies(decls)
    elif mode == "clones":
        clones(fs, blanked, int(sys.argv[2]) if len(sys.argv) > 2 else 6)


_closure = {}


def mod_file(m, raw):
    """The path of the tracked file for module name `m` (dots to slashes, also under `manual/`), or
    None when there is none.
    """
    rel = m.replace(".", "/") + ".lean"
    for pre in ("", "manual/", "LeanTests/../"):
        if pre + rel in raw:
            return pre + rel
    return None


def closure(f, raw):
    """Files `f` imports, transitively."""
    if f in _closure:
        return _closure[f]
    _closure[f] = set()
    acc = set()
    for m in re.findall(r"^import\s+(\S+)", raw.get(f, ""), flags=re.M):
        g = mod_file(m, raw)
        if g:
            acc.add(g)
            acc |= closure(g, raw)
    _closure[f] = acc
    return acc


def dead(fs, raw, blanked, decls):
    """Print the production declarations whose short name occurs nowhere else in production code
    that can see them (same file, or a file importing the declaring module; never from other files
    for `private`), with their test and manual use counts.
    """
    # token occurrences per (short name) -> list of (file, line)
    occ = defaultdict(list)
    for f, ls in blanked.items():
        for i, l in enumerate(ls):
            for t in TOKEN_RE.findall(l):
                for part in t.split("."):
                    occ[part].append((f, i + 1))
    manual = defaultdict(int)
    for f in fs:
        if kind(f) == "manual":
            for m in re.finditer(r"\{docstring\s+([^\s}]+)", raw.get(f, "")):
                manual[m.group(1).split(".")[-1]] += 1
    skip_attr = re.compile(r"export|extern|simp|macro|command_elab|implemented_by|init|builtin|term_elab|"
                           r"tactic|delab|app_unexpander|inherit_doc|csimp|reducible|instance")
    impl_targets = set()
    for f, t in raw.items():
        for m in re.finditer(r"implemented_by\s+([\w.]+)", t):
            impl_targets.add(m.group(1).split(".")[-1])
    rows = []
    for d in decls:
        if kind(d.file) != "prod" or not d.short:
            continue
        if d.kw in ("instance", "theorem", "lemma", "macro", "syntax", "notation", "elab", "axiom"):
            continue
        if d.short == "main" or skip_attr.search(d.attrs) or d.short in impl_targets:
            continue
        uses = {"prod": 0, "test": 0, "manual": manual.get(d.short, 0), "other": 0}
        private = "private" in d.mods
        for (f, ln) in occ.get(d.short, []):
            if f == d.file and d.line <= ln <= d.end:
                continue
            # a use can only come from the same file (always, and only, for `private`) or from a
            # file that imports the declaring module, directly or not
            if f != d.file and (private or d.file not in closure(f, raw)):
                continue
            uses[kind(f)] += 1
        if uses["prod"] == 0:
            rows.append((d, uses))
    rows.sort(key=lambda r: (r[0].file, r[0].line))
    print(f"# {len(rows)} production declarations with no production use outside their own text")
    print("# file:line | kw | name | test uses | manual uses | private?")
    for d, u in rows:
        priv = "private" if "private" in d.mods else ""
        print(f"{d.file}:{d.line} | {d.kw} | {d.ns + '.' if d.ns else ''}{d.name} | test={u['test']} | manual={u['manual']} | {priv}")


def dupnames(decls):
    """Print the short names of production declarations that are defined in more than one file, most
    frequent first.
    """
    by = defaultdict(list)
    for d in decls:
        if kind(d.file) == "prod" and d.short and d.kw not in ("instance", "theorem"):
            by[d.short].append(d)
    rows = [(k, v) for k, v in by.items() if len({d.file for d in v}) > 1]
    rows.sort(key=lambda kv: -len(kv[1]))
    print(f"# {len(rows)} short names defined in more than one production file")
    for k, v in rows:
        print(f"{k} x{len(v)}: " + ", ".join(f"{d.file}:{d.line}" for d in v))


def norm_body(d):
    """The declaration's body (from `:=`, `where` or `|` on) with its own name replaced by `SELF`
    and whitespace collapsed, for comparing bodies.
    """
    t = d.text
    t = re.sub(r"^.*?(:=|\bwhere\b|\|)", r"\1", t, count=1, flags=re.S)  # drop the head up to the body
    t = re.sub(r"\b" + re.escape(d.short) + r"\b", "SELF", t)
    return re.sub(r"\s+", " ", t).strip()


def dupbodies(decls):
    """Print the groups of production declarations (30+ characters of body) whose normalised bodies
    are identical.
    """
    by = defaultdict(list)
    for d in decls:
        if kind(d.file) != "prod" or d.kw in ("instance", "theorem", "structure", "inductive", "class"):
            continue
        b = norm_body(d)
        if len(b) < 30:
            continue
        sig = re.sub(r"\s+", " ", d.text.split(":=")[0]).split(d.short, 1)[-1]
        by[hashlib.sha1(b.encode()).hexdigest()].append((d, sig))
    rows = [v for v in by.values() if len(v) > 1]
    rows.sort(key=lambda v: -len(v))
    print(f"# {len(rows)} groups of production declarations with identical normalised bodies")
    for v in rows:
        print(f"x{len(v)}: " + ", ".join(f"{d.file}:{d.line} {d.short}" for d, _ in v))


def clones(fs, blanked, n):
    """Print the groups of production code regions that repeat as `n`-line windows in two or more
    places (comments and strings blanked, trivial lines dropped), largest first.
    """
    win = defaultdict(list)
    for f, ls in blanked.items():
        if kind(f) != "prod":
            continue
        norm = [(i + 1, re.sub(r"\s+", " ", l).strip()) for i, l in enumerate(ls)]
        norm = [(i, l) for i, l in norm if l and l not in ("end", ")", "]", "}", "do", "else", "| _ => none")
                and not l.startswith(("import ", "open ", "namespace ", "end "))]
        for k in range(len(norm) - n + 1):
            chunk = [l for _, l in norm[k:k + n]]
            if sum(len(c) for c in chunk) < 25 * n:
                continue
            h = hashlib.sha1("\n".join(chunk).encode()).hexdigest()
            win[h].append((f, norm[k][0], norm[k + n - 1][0]))
    # merge overlapping windows into ranges per group signature
    groups = defaultdict(set)
    for h, sites in win.items():
        if len(sites) < 2:
            continue
        groups[tuple(sorted((s[0]) for s in sites))].add(tuple(sorted(sites)))
    out = []
    for key, sitesets in groups.items():
        # coalesce per file position
        ranges = defaultdict(list)
        for ss in sitesets:
            for f, a, b in ss:
                ranges[f].append((a, b))
        merged = []
        for f, rs in ranges.items():
            rs.sort()
            cur = list(rs[0])
            for a, b in rs[1:]:
                if a <= cur[1] + 1:
                    cur[1] = max(cur[1], b)
                else:
                    merged.append((f, cur[0], cur[1])); cur = [a, b]
            merged.append((f, cur[0], cur[1]))
        size = max(b - a + 1 for _, a, b in merged)
        out.append((size, merged))
    out.sort(key=lambda x: -x[0])
    print(f"# {len(out)} clone groups ({n}-line windows, comments/strings blanked)")
    for size, merged in out:
        print(f"{size} lines: " + ", ".join(f"{f}:{a}-{b}" for f, a, b in sorted(merged)))


if __name__ == "__main__":
    main()
