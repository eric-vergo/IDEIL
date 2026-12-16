#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
"""Purity gate, documentation and ledger part (called by scripts/purity-check.sh).

    python3 -I scripts/purity-doc.py check [FILE...]   # header + per-function comments (default: the ledger's code files)
    python3 -I scripts/purity-doc.py ledger            # every tracked non-Lean file is in docs/PURITY.md's ledger
    python3 -I scripts/purity-doc.py selftest          # proves both checks catch what they should
    python3 -I scripts/purity-doc.py chapter [--check] # the manual's Non-Lean Surface chapter from the ledger
    python3 -I scripts/purity-doc.py totals            # non-Lean lines by group, and the Lean share

A file written for IDEiL (C, Objective-C, shell, Python, JavaScript, Swift, HTML, plist) starts with the Apache
header (the two lines of HEADER: licence and authors, no copyright line) followed by a comment saying what it is for, and every function in
it has a comment: on the line(s) directly above, at the end of its first line, or (for a run of short
definitions with no blank line between them) a comment above the run that names it. Python docstrings
count. Python because the parsing (Python's own `ast`, the ledger's Markdown table) is ordinary text
processing that no Lean tool in this repository does, and the gate must run without building anything.
"""

import ast
import fnmatch
import os
import re
import subprocess
import sys
import tempfile
import warnings

warnings.simplefilter("ignore", SyntaxWarning)  # the files checked are not ours to compile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "docs", "PURITY.md")
HEADER = (
    "Released under Apache 2.0 license as described in the file LICENSE.",
    "Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)",
)
# These are the same exact credits as the Lean style checker accepts (docs/STYLE.md).
AUTHOR_LINES = (
    HEADER[1],
    "Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)",
    "Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)",
)
OLD_COPYRIGHT = "Copyright (c) 2026 Eric Vergo. All rights reserved."  # a header's copyright line
LANG = {".c": "c", ".h": "c", ".m": "c", ".sh": "sh", ".py": "py", ".js": "js", ".mjs": "js",
        ".swift": "swift", ".html": "markup", ".plist": "markup"}

C_DEF = re.compile(r"^(?:LEAN_EXPORT\s+|static\s+|inline\s+|extern\s+)*[A-Za-z_][\w \*]*?[\s\*]\*?([A-Za-z_]\w*)\s*\(")
C_METHOD = re.compile(r"^[-+]\s*\([^)]*\)\s*(\w+)")
SH_DEF = re.compile(r"^\s*(?:function\s+)?([A-Za-z_][\w:-]*)\s*\(\)\s*(?:\{|\(|$)|^\s*function\s+([A-Za-z_][\w:-]*)\s*\{")
JS_FUN = re.compile(r"^\s*(?:export\s+)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)\s*\(")
SWIFT_DEF = re.compile(r"^\s*(?:@\w+\s+)*(?:(?:public|private|fileprivate|internal|static|final|override|"
                       r"mutating|nonisolated)\s+)*(?:func|struct|class|enum|protocol|actor)\s+(\w+)")
JS_ARROW = re.compile(r"^(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s+)?"
                      r"(?:function\b|\([^)]*\)\s*=>|[A-Za-z_$][\w$]*\s*=>)")


def words(text):
    """The number of words (two letters or more) in a comment's text."""
    return len(re.findall(r"[A-Za-z]{2,}", text))


def leading_comment(lang, lines):
    """The text of the file's leading comments (shebang, XML prolog and blank lines skipped)."""
    out, i, in_block = [], 0, False
    if lang == "py":
        while i < len(lines) and (lines[i].startswith("#") or not lines[i].strip()):
            out.append(lines[i].lstrip("#")); i += 1
        try:
            doc = ast.get_docstring(ast.parse("\n".join(lines)))
        except SyntaxError:
            doc = None
        return "\n".join(out) + "\n" + (doc or "")
    for l in lines[:80]:
        s = l.strip()
        if lang == "markup":
            if in_block:
                out.append(s); in_block = "-->" not in s; continue
            if s.startswith(("<?xml", "<!DOCTYPE", "<!doctype")) or not s:
                continue
            if s.startswith("<!--"):
                out.append(s); in_block = "-->" not in s; continue
            break
        if lang in ("c", "swift"):
            if in_block:
                out.append(s); in_block = "*/" not in s; continue
            if s.startswith("/*"):
                out.append(s); in_block = "*/" not in s; continue
            if s.startswith("//") or not s:
                out.append(s); continue
            break
        if lang == "sh":
            if s.startswith("#") or not s:
                out.append(s.lstrip("#")); continue
            break
        if lang == "js":
            if in_block:
                out.append(s); in_block = "*/" not in s; continue
            if s.startswith("/*"):
                out.append(s); in_block = "*/" not in s; continue
            if s.startswith(("//", "#!")) or not s:
                out.append(s); continue
            break
    return "\n".join(out)


def header_problems(lang, lines):
    """What the file's header lacks: the two header lines, a purpose comment after them; and a
    copyright line must be absent."""
    text = leading_comment(lang, lines)
    flat = re.sub(r"\s+", " ", re.sub(r"(^|\n)\s*(\*|//|#)", " ", text))
    # Strip only the surrounding comment syntax. A matching prefix would accept extra names.
    fields = [re.sub(r"\s*(?:\*/|-->)$", "", re.sub(r"^\s*(?:/\*|\*|//|<!--)?\s*", "", line))
              for line in text.splitlines()]
    # A block comment can hold both lines on one physical line.
    fields = [part for field in fields for part in
              ([HEADER[0], field[len(HEADER[0]) + 1:]] if field.startswith(HEADER[0] + " ") else [field])]
    authors = [field for field in fields if field.startswith("Authors:")]
    if HEADER[0] not in fields:
        return ["no Apache header (" + HEADER[0] + ")"]
    if (len(authors) != 1 or authors[0] not in AUTHOR_LINES
            or fields.index(authors[0]) != fields.index(HEADER[0]) + 1):
        return ["missing or malformed authors line (docs/STYLE.md)"]
    if OLD_COPYRIGHT in flat:
        return ["the header carries a copyright line (docs/design/gates.md)"]
    rest = flat.replace(HEADER[0], " ").replace(authors[0], " ")
    if words(rest) < 8:
        return ["the header says nothing about the file (a purpose comment after the header lines)"]
    return []


def trailing_comment(lang, line):
    """The text of a comment at the end of a definition's first line, or ''."""
    if lang in ("c", "js", "swift"):
        m = re.search(r"(/\*.*?\*/|//.*)\s*$", line)
        return m.group(1) if m else ""
    if lang == "sh":
        m = re.search(r"\s#\s.*$", line)
        return m.group(0) if m else ""
    return ""


def is_comment_end(lang, s):
    """Whether a stripped line ends a comment (so the definition below it is documented)."""
    if lang == "sh":
        return s.startswith("#")
    return s.endswith("*/") or s.startswith("//") or s.startswith("* ") or s == "*"


def comment_above(lang, lines, i):
    """The comment block ending on line i - 1 (text), or None."""
    if i == 0 or not is_comment_end(lang, lines[i - 1].strip()):
        return None
    j, block = i - 1, []
    while j >= 0:
        s = lines[j].strip()
        if lang == "sh":
            if not s.startswith("#"):
                break
            block.append(s); j -= 1; continue
        block.append(s)
        if s.startswith("/*") or "/*" in s or s.startswith("//"):
            if not (s.startswith("//") and j > 0 and lines[j - 1].strip().startswith("//")):
                break
        j -= 1
    return "\n".join(reversed(block))


def run_comment(lang, lines, i):
    """For a definition in a run of lines with no blank line: the comment that heads the run."""
    j = i - 1
    while j >= 0:
        s = lines[j].strip()
        if not s or is_comment_end(lang, s):
            break
        l = lines[j]
        is_def = {"c": lambda: C_DEF.match(l) or C_METHOD.match(l), "sh": lambda: SH_DEF.match(l),
                  "js": lambda: JS_FUN.match(l) or JS_ARROW.match(l), "swift": lambda: SWIFT_DEF.match(l)}[lang]()
        if not (l[:1] in (" ", "\t") or s.startswith(("}", ")")) or is_def):
            return None
        j -= 1
    if j < 0 or not is_comment_end(lang, lines[j].strip()):
        return None
    return comment_above(lang, lines, j + 1)


def names_for(name, selector=None):
    """The spellings a run comment may use for a function: its name, an `_suffix`, a selector part."""
    out = {name}
    for k in range(1, len(name)):
        if name[k] == "_" and len(name) - k >= 4:
            out.add(name[k:])
    for part in selector or []:
        if len(part) >= 6:
            out.add(part)
    return out


def documented(lang, lines, i, name, selector=None):
    """Whether the definition on line i has a comment: above, trailing, or heading its run."""
    above = comment_above(lang, lines, i)
    if above is not None and words(above) >= 3:
        return True
    if words(trailing_comment(lang, lines[i])) >= 3:
        return True
    head = run_comment(lang, lines, i)
    if head is not None and any(re.search(r"(?<![\w$])" + re.escape(n) + r"(?![\w$])" if n[0] != "_"
                                          else re.escape(n) + r"(?![\w$])", head) for n in names_for(name, selector)):
        return True
    return False


def c_definitions(lines):
    """(line index, name, selector parts) of each C function and Objective-C method definition."""
    out, in_block = [], False
    for i, l in enumerate(lines):
        s = l.strip()
        if in_block:
            in_block = "*/" not in s; continue
        if s.startswith("/*") and "*/" not in s:
            in_block = True; continue
        m = C_METHOD.match(l)
        if m:
            sel = re.findall(r"(\w+)\s*:", re.sub(r"\([^)]*\)", " ", l.split("{")[0]))
            out.append((i, m.group(1), sel)); continue
        l = re.sub(r"__attribute__\s*\(\(.*?\)\)\s*", "", l)
        m = C_DEF.match(l)
        if not m or l.startswith(("typedef", "#", "return", " ", "\t", "}", "@")):
            continue
        if m.group(1) in ("if", "for", "while", "switch", "sizeof", "__attribute__"):
            continue
        head, j = l, i
        while "{" not in head and ";" not in head and j + 1 < len(lines) and j - i < 6:
            j += 1; head += lines[j]
        code = re.sub(r"/\*.*?\*/|//.*", "", head)
        if "{" in code and (";" not in code or code.index("{") < code.index(";")) and "=" not in code.split("(")[0]:
            out.append((i, m.group(1), None))
    return out


def sh_definitions(lines):
    """(line index, name) of each shell function definition."""
    out = []
    for i, l in enumerate(lines):
        m = SH_DEF.match(l)
        if m and not l.lstrip().startswith("#"):
            out.append((i, m.group(1) or m.group(2)))
    return out


def js_definitions(lines):
    """(line index, name) of each JavaScript function declaration and top-level arrow function."""
    out = []
    for i, l in enumerate(lines):
        m = JS_FUN.match(l) or JS_ARROW.match(l)
        if m and not l.lstrip().startswith(("//", "*")):
            out.append((i, m.group(1)))
    return out


def swift_definitions(lines):
    """(line index, name) of each Swift function, method and type declaration (types are documented
    like functions; the ledger lists the top-level ones, as it lists Python's classes)."""
    out = []
    for i, l in enumerate(lines):
        m = SWIFT_DEF.match(l)
        if m and not l.lstrip().startswith(("//", "*")):
            out.append((i, m.group(1)))
    return out


def py_problems(path, src):
    """Python functions (any depth) with neither a docstring nor a comment directly above."""
    lines, out = src.split("\n"), []
    try:
        tree = ast.parse(src, path)
    except SyntaxError as e:
        return [f"does not parse: {e}"]
    for node in ast.walk(tree):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            doc = ast.get_docstring(node)
            if doc and words(doc) >= 3:
                continue
            first = (node.decorator_list[0].lineno if node.decorator_list else node.lineno) - 1
            above = lines[first - 1].strip() if first > 0 else ""
            tail = re.search(r"#\s.*$", lines[node.lineno - 1])
            if (above.startswith("#") and words(above) >= 3) or (tail and words(tail.group(0)) >= 3):
                continue
            out.append(f"{node.lineno}: function `{node.name}` has no docstring or comment")
    return out


def file_problems(path):
    """Every documentation problem of one file (path relative to the repository)."""
    lang = LANG.get(os.path.splitext(path)[1])
    if lang is None:
        return []
    with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as f:
        src = f.read()
    lines = src.split("\n")
    out = [f"header: {p}" for p in header_problems(lang, lines)]
    if lang == "py":
        return out + py_problems(path, src)
    if lang == "c":
        for i, name, sel in c_definitions(lines):
            if not documented(lang, lines, i, name, sel):
                out.append(f"{i + 1}: function `{name}` has no comment")
    elif lang == "sh":
        for i, name in sh_definitions(lines):
            if not documented(lang, lines, i, name):
                out.append(f"{i + 1}: function `{name}` has no comment")
    elif lang == "js":
        for i, name in js_definitions(lines):
            if not documented(lang, lines, i, name):
                out.append(f"{i + 1}: function `{name}` has no comment")
    elif lang == "swift":
        for i, name in swift_definitions(lines):
            if not documented(lang, lines, i, name):
                out.append(f"{i + 1}: function `{name}` has no comment")
    return out


def count_functions(path):
    """(functions, documented) of one file, for the ledger's totals."""
    lang = LANG.get(os.path.splitext(path)[1])
    full = os.path.join(ROOT, path)
    src = open(full, encoding="utf-8", errors="replace").read(); lines = src.split("\n")
    if lang == "py":
        try:
            n = sum(isinstance(x, (ast.FunctionDef, ast.AsyncFunctionDef)) for x in ast.walk(ast.parse(src)))
        except SyntaxError:
            return 0, 0
        return n, n - len([p for p in py_problems(path, src) if "function" in p])
    defs = {"c": lambda: [(i, n, s) for i, n, s in c_definitions(lines)],
            "sh": lambda: [(i, n, None) for i, n in sh_definitions(lines)],
            "js": lambda: [(i, n, None) for i, n in js_definitions(lines)],
            "swift": lambda: [(i, n, None) for i, n in swift_definitions(lines)]}.get(lang)
    if defs is None:
        return 0, 0
    ds = defs()
    return len(ds), sum(documented(lang, lines, i, n, s) for i, n, s in ds)


def top_level_names(path):
    """The names a ledger row lists for a file: its top-level functions (C: every function), its
    Objective-C classes (`@implementation`) and Python classes; methods and nested functions are only
    documented in the file."""
    lang = LANG.get(os.path.splitext(path)[1])
    src = open(os.path.join(ROOT, path), encoding="utf-8", errors="replace").read()
    lines = src.split("\n")
    if lang == "c":
        names = [n for _, n, sel in c_definitions(lines) if sel is None]
        names += re.findall(r"^@implementation\s+(\w+)", src, re.M)
    elif lang == "sh":
        names = [n for i, n in sh_definitions(lines) if not lines[i][:1].isspace()]
    elif lang == "js":
        names = [n for i, n in js_definitions(lines) if not lines[i][:1].isspace()]
    elif lang == "swift":
        names = [n for i, n in swift_definitions(lines) if not lines[i][:1].isspace()]
    elif lang == "py":
        try:
            body = ast.parse(src).body
        except SyntaxError:
            return []
        names = [x.name for x in body if isinstance(x, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef))]
    else:
        names = []
    return list(dict.fromkeys(names))


def listed_names(cell):
    """The names in a ledger row's functions cell (`a`, `b`, ...; a dash or `none` for none)."""
    return [t for t in (x.strip("`") for x in re.split(r"[,\s]+", cell)) if t and t not in ("-", "—", "none")]


# ---------------------------------------------------------------- the ledger

def ledger_rows():
    """The rows of docs/PURITY.md's ledger table: (path or glob, kind, the row's cells)."""
    text = open(LEDGER, encoding="utf-8").read()
    m = re.search(r"<!-- ledger:begin -->(.*?)<!-- ledger:end -->", text, re.S)
    if not m:
        return None
    rows = []
    for l in m.group(1).split("\n"):
        r = re.match(r"^\|\s*`([^`]+)`\s*\|\s*([a-z-]+)\s*\|(.*)\|\s*$", l)
        if r:
            rows.append((r.group(1), r.group(2), [c.strip() for c in r.group(3).split("|")]))
    return rows


KINDS = ("code", "third-party", "data", "fixture", "docs", "config", "generated")


def matches(pattern, path):
    """Whether a ledger path or glob (`dir/**`, `*`) covers a tracked path."""
    if pattern.endswith("/**"):
        return path.startswith(pattern[:-2])
    return fnmatch.fnmatchcase(path, pattern) if any(c in pattern for c in "*?[") else path == pattern


def tracked_non_lean():
    """`git ls-files` minus the Lean sources."""
    out = subprocess.run(["git", "-C", ROOT, "ls-files", "-z"], capture_output=True, check=True).stdout
    return [p for p in out.decode().split("\0")
            if p and not p.endswith(".lean")]


def code_files(rows=None):
    """The ledger's own code files (kind `code`, exact paths) that exist."""
    rows = rows if rows is not None else ledger_rows() or []
    return [p for p, k, _ in rows if k == "code" and not any(c in p for c in "*?[") and os.path.exists(os.path.join(ROOT, p))]


def header_text(path):
    """The file's leading comments as one line: comment markers dropped, whitespace collapsed."""
    lang = LANG.get(os.path.splitext(path)[1])
    lines = open(os.path.join(ROOT, path), encoding="utf-8", errors="replace").read().split("\n")
    text = leading_comment(lang, lines)
    return re.sub(r"\s+", " ", re.sub(r"(?m)^\s*(/\*+|\*+/?|#+|//+|<!--|-->)", " ", text)).strip()


def cut_short(cell, header):
    """Whether a ledger cell is a sentence of the file's header cut off in the middle: the cell
    without its final full stop occurs in the header, followed by more words, not by a full stop
    or a clause mark (`;`, `:`, `,`, `)`). Short cells are not judged."""
    if not cell.endswith(".") or len(cell) < 24:
        return False
    i = header.find(cell[:-1])
    return i >= 0 and header[i + len(cell) - 1:i + len(cell)] == " "


def ledger_problems(files=None):
    """Tracked non-Lean files outside the ledger; code files covered only by a glob; stale rows."""
    rows = ledger_rows()
    if rows is None:
        return ["docs/PURITY.md has no <!-- ledger:begin --> ... <!-- ledger:end --> table"]
    out = [f"ledger row `{p}`: kind `{k}` is not one of {', '.join(KINDS)}" for p, k, _ in rows if k not in KINDS]
    files = tracked_non_lean() if files is None else files
    exact = {p: k for p, k, _ in rows if not any(c in p for c in "*?[")}
    for f in files:
        if f in exact:
            continue
        hit = [k for p, k, _ in rows if matches(p, f)]
        if not hit:
            out.append(f"{f}: not in the ledger (docs/PURITY.md)")
        elif LANG.get(os.path.splitext(f)[1]) in ("c", "sh", "py", "js", "swift") and not set(hit) & {"fixture", "third-party"}:
            out.append(f"{f}: code covered only by a glob row; give it its own row")
    for p, k, cells in rows:
        if not any(matches(p, f) for f in files):
            out.append(f"ledger row `{p}` matches no tracked file")
        if len(cells) != 5:
            out.append(f"ledger row `{p}`: {len(cells) + 2} cells, the table has 7"); continue
        if not all(cells[:4]):
            out.append(f"ledger row `{p}`: group, purpose, why not Lean and licence must all be filled in")
        if k == "code" and p in exact and os.path.exists(os.path.join(ROOT, p)) \
                and LANG.get(os.path.splitext(p)[1]):
            head = header_text(p)
            out += [f"ledger row `{p}`: the {what} stops mid-sentence (the header goes on)"
                    for what, c in (("purpose", cells[1]), ("why not Lean", cells[2])) if cut_short(c, head)]
        if k == "code" and p in exact and os.path.exists(os.path.join(ROOT, p)):
            have, said = top_level_names(p), listed_names(cells[4])
            out += [f"{p}: `{n}` is not in its ledger row's functions" for n in have if n not in said]
            out += [f"ledger row `{p}` lists `{n}`, which the file does not define" for n in said if n not in have]
    for f in files:
        if (f.startswith("c/") or f.startswith("mac/")) and LANG.get(os.path.splitext(f)[1]) == "c" \
                and exact.get(f) != "code":
            out.append(f"{f}: C / Objective-C needs its own `code` row")
    return out


# ---------------------------------------------------------------- the manual chapter

CHAPTER = os.path.join(ROOT, "manual", "Manual", "NonLean.lean")
CHAPTER_HEAD = """/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

/-! Generated by `python3 -I scripts/purity-doc.py chapter` from the ledger in `docs/PURITY.md`;
do not edit by hand (`scripts/purity-check.sh` fails when it is stale). -/

-- a long part (one heading's entries) needs more than the default recursion depth to elaborate
set_option maxRecDepth 32768

#doc (Manual) "Non-Lean Surface" =>
%%%
tag := "non-lean-surface"
%%%

"""
CHAPTER_INTRO = """IDEiL is written in Lean wherever Lean can do the job. The remaining part is small, and is kept
small on purpose. It has these parts:

* C and Objective-C files, where Lean has no binding to an interface of the operating system.
  These interfaces are raw terminal mode, a few system calls, AppKit menus, windows and input,
  WebKit views, and Metal for drawing.
* shell and Python scripts that build, bundle and test the program
* the JavaScript of the terminal test harness
* data: third-party fonts, scripts and colors, images, and test fixtures.

The list below has each such file, with one entry for each file or for each tree of data. Each
entry tells what the file is for, why it is not Lean, and its license. For code, it also gives the
functions that the file defines at top level. IDEiL's own files start with the Apache 2.0
header and a comment that tells what they are for. Each function in them has a comment. Each C and
Objective-C file has fewer than a hundred lines.

A gate in the test suite (`scripts/purity-check.sh`) fails in these cases:

* A tracked file is missing from the list.
* A file does not have its header, or a function does not have its comment.
* A listed function does not exist.
* A C file grows past the limit.

The third-party notices are in `docs/THIRD-PARTY.md` and in the About panel of the app.
"""


def esc(text):
    """Text for Verso markup: the characters Verso gives a meaning escaped, except inside `code`."""
    parts = re.split(r"(`[^`]*`)", text)
    ident = r"(?<![\w`$])(\$?[A-Za-z0-9_.*-]*[_/][A-Za-z0-9_./*<>-]*[A-Za-z0-9_*>])"
    parts = [p if p.startswith("`") else re.sub(ident, r"`\1`", p) for p in parts]  # names, paths as code
    parts = re.split(r"(`[^`]*`)", "".join(parts))
    return "".join(p if p.startswith("`") else re.sub(r"([*_\[\]{}$#<>|~^\\])", r"\\\1", p) for p in parts)


def wrap(text, indent, width=100):
    """Wrap at spaces outside code spans, lines at most `width` codepoints where a word allows."""
    words_, cur, out, inside = [], "", [], False
    for tok in re.split(r"( )", text):
        if tok == " " and not inside:
            words_.append(cur); cur = ""
        else:
            cur += tok; inside ^= tok.count("`") % 2 == 1
    words_.append(cur)
    line = indent
    for w in (x for x in words_ if x):
        if len(line) + len(w) + 1 > width and line.strip():
            out.append(line.rstrip()); line = indent
        line += w + " "
    out.append(line.rstrip())
    return "\n".join(out)


def chapter_text():
    """The chapter, from the ledger rows grouped in their order."""
    rows = ledger_rows() or []
    groups = list(dict.fromkeys(cells[0] for _, _, cells in rows if cells))
    out = [CHAPTER_HEAD, CHAPTER_INTRO]
    for g in groups:
        tag = "non-lean-" + re.sub(r"[^a-z0-9]+", "-", g.lower()).strip("-")
        # the page's directory: the title's words joined by `-` (Verso's own slug spells
        # punctuation as `___`, `_LPAR_`, `_RPAR_`)
        slug = re.sub(r"[^A-Za-z0-9]+", "-", g).strip("-")
        out.append(f"\n# {esc(g)}\n%%%\ntag := \"{tag}\"\nfile := \"{slug}\"\n%%%\n")
        for p, k, cells in rows:
            if cells[0] != g:
                continue
            _, purpose, why, lic, fns = cells
            # a `<br>` in the purpose cell starts a new paragraph (one topic, at most six sentences)
            paras = [x.strip() for x in purpose.split("<br>")] + [f"Why not Lean: {why}"]
            tail = f"License: {lic}."
            names = listed_names(fns)
            if names:
                tail += " The file defines " + ", ".join(f"`{n}`" for n in names) + "."
            body = "\n\n".join(wrap(esc(x), "  ") for x in paras + [tail])
            out.append(f": `{p}` ({k})\n\n{body}\n")
    return "\n".join(out).rstrip() + "\n"


def chapter(check):
    """Write the chapter, or (check) report whether the tracked one is current."""
    text = chapter_text()
    cur = open(CHAPTER, encoding="utf-8").read() if os.path.exists(CHAPTER) else ""
    if check:
        if cur != text:
            print("FAIL manual/Manual/NonLean.lean is stale: python3 -I scripts/purity-doc.py chapter")
            return 1
        print("ok   manual/Manual/NonLean.lean matches the ledger")
        return 0
    open(CHAPTER, "w", encoding="utf-8").write(text)
    print("wrote manual/Manual/NonLean.lean")
    return 0


def totals():
    """Non-Lean lines of IDEiL's own code by group and language, and the Lean lines beside them."""
    rows = ledger_rows() or []
    by, own = {}, 0
    for p, k, cells in rows:
        if k != "code" or not os.path.exists(os.path.join(ROOT, p)):
            continue
        n = sum(1 for _ in open(os.path.join(ROOT, p), encoding="utf-8", errors="replace"))
        key = (cells[0], LANG.get(os.path.splitext(p)[1], "other"))
        f, l = by.get(key, (0, 0)); by[key] = (f + 1, l + n); own += n
    lean = 0
    for f in subprocess.run(["git", "-C", ROOT, "ls-files", "*.lean"], capture_output=True, text=True).stdout.split():
        lean += sum(1 for _ in open(os.path.join(ROOT, f), encoding="utf-8", errors="replace"))
    print("| Group | Language | Files | Lines |\n|---|---|---|---|")
    for (g, lang), (f, l) in by.items():
        print(f"| {g} | {lang} | {f} | {l} |")
    def lines(fs):
        """The total line count of files `fs` (paths relative to the repository)."""
        return sum(sum(1 for _ in open(os.path.join(ROOT, f), encoding="utf-8", errors="replace")) for f in fs)
    ships = [p for p, k, c in rows if k == "code" and os.path.exists(os.path.join(ROOT, p))
             and p.startswith(("c/", "mac/")) and p != "c/ideil_aeguard.c"]
    leanp = [f for f in subprocess.run(["git", "-C", ROOT, "ls-files", "*.lean"], capture_output=True,
             text=True).stdout.split() if f.startswith(("Ideil/", "IdeilGui/")) or "/" not in f and f != "lakefile.lean"]
    a, b = lines(ships), lines(leanp)
    print(f"\nThe product (what the executables and the app are built from): Lean {b} lines, non-Lean {a} lines "
          f"({len(ships)} files): {100 * b / (a + b):.1f} % Lean.")
    print(f"Everything IDEiL wrote: non-Lean {own} lines, Lean {lean} lines (incl. tests and the manual): "
          f"{100 * lean / (lean + own):.1f} % Lean.")


# ---------------------------------------------------------------- self-test

SELFTEST = {
    "c": ("t.c", "/* {H} */\n/* What this file is for, in a few words here. */\n#include <stdio.h>\n"
          "{DOC}int f(int x) {{ return x; }}\n"),
    "m": ("t.m", "/* {H} */\n/* What this file is for, in a few words here. */\n#import <Cocoa/Cocoa.h>\n"
          "@implementation T\n{DOC}- (void)fire:(id)s {{ }}\n@end\n"),
    "sh": ("t.sh", "#!/usr/bin/env bash\n# {H}\n# What this file is for, in a few words here.\n"
           "set -u\n{DOC}f() {{ echo; }}\n"),
    "py": ("t.py", "# {H}\n\"\"\"What this file is for, in a few words here.\"\"\"\n\n\n{DOC}def f():\n    return 1\n"),
    "js": ("t.mjs", "// {H}\n// What this file is for, in a few words here.\nconst x = 1;\n{DOC}export function f() {{ return 1; }}\n"),
    "markup": ("t.html", "<!-- {H} -->\n<!-- What this file is for, in a few words here. -->\n"
               "{DOC}<html></html>\n"),
    "swift": ("t.swift", "// {H}\n// What this file is for, in a few words here.\nimport Foundation\n"
              "{DOC}func f() -> Int {{ 1 }}\n"),
}
DOCS = {"markup": "<!-- Documented example. -->\n", "c": "/* Returns its argument unchanged. */\n", "m": "/* Fires the menu item's action. */\n",
        "sh": "# Prints an empty line.\n", "py": "# Returns the number one.\n", "js": "// Returns the number one.\n",
        "swift": "// Returns the number one.\n"}


def selftest():
    """Each language: a documented file passes; no header, or one undocumented function, fails.
    The ledger: an unlisted file fails, a listed one passes."""
    global ROOT
    saved, ok = ROOT, True
    with tempfile.TemporaryDirectory() as d:
        ROOT = d
        for lang, (name, tmpl) in SELFTEST.items():
            hdr = (" ".join(HEADER) if lang in ("c", "m") else
                   "\n# ".join(HEADER) if lang in ("sh", "py") else "\n// ".join(HEADER))
            if lang == "markup":
                hdr = "\n".join(HEADER)
            old = (OLD_COPYRIGHT + " " if lang in ("c", "m") else
                   OLD_COPYRIGHT + ("\n# " if lang in ("sh", "py") else "\n// ")) + hdr
            cases = {"documented": (tmpl.format(H=hdr, DOC=DOCS[lang]), False),
                     "undocumented function": (tmpl.format(H=hdr, DOC=""), True),
                     "a header with a copyright line": (tmpl.format(H=old, DOC=DOCS[lang]), True),
                     "no header": (tmpl.format(H="(c) someone", DOC=DOCS[lang]), True)}
            if lang == "markup":
                del cases["undocumented function"]
            for authors in AUTHOR_LINES + ("", "Authors: GPT-6.3 Astra (OpenAI)", HEADER[1] + ", Other",
                                            AUTHOR_LINES[1].replace("6.3", "6"), AUTHOR_LINES[2] + ", Other"):
                src = tmpl.format(H=hdr.replace(HEADER[1], authors), DOC=DOCS[lang])
                cases["credits " + authors] = (src, authors not in AUTHOR_LINES)
            cases["missing license"] = (tmpl.format(H=hdr.replace(HEADER[0], ""), DOC=DOCS[lang]), True)
            cases["duplicate credits"] = (tmpl.format(H=hdr + "\n" + hdr, DOC=DOCS[lang]), True)
            for what, (src, should_fail) in cases.items():
                open(os.path.join(d, name), "w").write(src)
                probs = file_problems(name)
                good = bool(probs) == should_fail
                ok &= good
                print(f"  {'ok  ' if good else 'FAIL'} {lang:2} {what}: {'; '.join(probs) or 'no problems'}")
    ROOT = saved
    rows = ledger_rows() or []
    listed = next((p for p, k, _ in rows if k == "code"), None)
    head = "Loads the fonts, then asks Lean for a full repaint; main thread only."
    for what, cell, should_fail in (("a whole sentence", head, False),
                                    ("a clause", "Loads the fonts, then asks Lean for a full repaint.", False),
                                    ("a sentence cut mid-way", "Loads the fonts, then asks Lean for a.", True)):
        good = cut_short(cell, head) == should_fail
        ok &= good
        print(f"  {'ok  ' if good else 'FAIL'} ledger, {what}: {'cut short' if cut_short(cell, head) else 'whole'}")
    for what, files, should_fail in (("a listed file", [listed] if listed else [], False),
                                     ("an unlisted file", ["scripts/not-in-the-ledger.sh"], True)):
        probs = [p for p in ledger_problems(files) if not p.startswith("ledger row")]
        good = bool(probs) == should_fail and (listed is not None)
        ok &= good
        print(f"  {'ok  ' if good else 'FAIL'} ledger, {what}: {'; '.join(probs) or 'no problems'}")
    return ok


def main(argv):
    """Command line: check | ledger | selftest | count."""
    cmd = argv[1] if len(argv) > 1 else "check"
    if cmd == "selftest":
        ok = selftest()
        print("purity-doc selftest:", "PASS" if ok else "FAIL")
        return 0 if ok else 1
    if cmd == "ledger":
        probs = ledger_problems()
        for p in probs:
            print("FAIL", p)
        print(f"ledger: {len(tracked_non_lean())} tracked non-Lean files, {len(probs)} problem(s)")
        return 1 if probs else 0
    if cmd == "chapter":
        return chapter("--check" in argv)
    if cmd == "totals":
        totals(); return 0
    if cmd == "count":
        for f in argv[2:] or code_files():
            n, d = count_functions(f)
            print(f"{n}\t{d}\t{f}")
        return 0
    files = argv[2:] or code_files()
    bad = 0
    for f in files:
        for p in file_problems(f):
            print(f"FAIL {f}:{p}"); bad += 1
    print(f"docs: {len(files)} file(s), {bad} problem(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
