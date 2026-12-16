#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
"""Style gate for IDEiL's Lean files: the text rules of docs/STYLE.md (called by style-check.sh).

    bash scripts/style-check.sh                       report: counts per rule and group; fails
                                                      only on a violation under scripts/style-enforced.txt,
                                                      or on a `removal` or `raw-print` violation in any file
    bash scripts/style-check.sh --list [SEL...]       every violation as file:line:col: rule: message
    bash scripts/style-check.sh --enforce [SEL...]    the same, exit 1 on any (default SEL: the
                                                      entries of scripts/style-enforced.txt)
    bash scripts/style-check.sh --fix-safe SEL...     apply the mechanical fixes (see --explain)
    bash scripts/style-check.sh --explain RULE|all    what a rule means and how to fix it
    bash scripts/style-check.sh --selftest            every rule on generated fixtures
  options: --doc (also run `lake exe ideil-doc-check --tsv` and add its `doc` rows),
           --markdown (the report as Markdown tables), --root DIR (check another tree)

SEL is a file, a directory ending in `/` (everything below it), a glob (`*` within one path
segment, `**` across segments) or `--group NAME` (a fixed group of directories: GROUPS).
The files checked are the tracked `.lean` files except the test inputs under `tests/` and the
vendored code under `vendor/`. Python because the gate must run in a second without building
anything, and the one thing it needs, a scanner that knows Lean's comments from its string
literals, is ordinary text processing.
"""

import codecs
import os
import re
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import home_isolate  # noqa: E402  (the suites' toolchain: home_isolate.toolchain_dir)

sys.path.pop(0)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENFORCED = os.path.join("scripts", "style-enforced.txt")
MAX_COLS = 100
HEADER = [
    "/-",
    "Released under Apache 2.0 license as described in the file LICENSE.",
    "Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)",
    "-/",
]
# Exact author lines keep the license and block delimiters fixed for each contributor combination.
AUTHOR_LINES = (
    HEADER[2],
    "Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)",
    "Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)",
)
HEADERS = [HEADER[:2] + [authors, HEADER[3]] for authors in AUTHOR_LINES]
# A header with a copyright line; --fix-safe rewrites it.
OLD_HEADERS = [[
    "/-",
    "Copyright (c) 2026 Eric Vergo. All rights reserved.",
    "Released under Apache 2.0 license as described in the file LICENSE.",
    authors,
    "-/",
] for authors in ("Authors: Eric Vergo", HEADER[2])]


# The id examples and the id patterns of this file are stored in ROT13 (`rot`), so that the release
# check (scripts/release_check.py) finds no work id in it and needs no exemption for it.
def rot(text):
    """ROT13 of `text` (its own inverse)."""
    return codecs.decode(text, "rot13")


# Ticket and history references: a work unit's id (capitals and a number, a dash and a part), a
# bug id (capitals, a number, a dash, a number), the ids of the usability and visual series and of
# the fix units, and a working round with its number.
TICKET = re.compile(rot(r"\o(?:JC-?\q[\j-]*|DN\q+-[\j/-]+|DN-\q[\j/-]*|HFE\q[\j-]*|"
                        r"IVF-\q[\j-]*|G" r"5-[\j-]+|S-(?:\q+|[N-M])\o|[Ee]bhaq[ -]\q+)"))
# A bare id (one capital and one or two digits, maybe a letter; not F, whose digits are function
# keys) where it can only be a reference: a comment's or docstring's first word followed by `:`,
# alone in parentheses or at the end of a comment, or a hot-spot block marker (`-- <id> begin`).
TICKET_BARE = re.compile(rot(r"(?:^|(?<=\()|(?<=-- )|(?<=/-- )|(?<=/-! ))[NOPQRZBCFGHI"
                             r"JK]\q{1,2}[n-q]?(?=:(?:\f|$)|\)|\f+(?:ortva|raq)\o|\f*$)"))
HEADER_LINE = re.compile(r"^(?:(?:public\s+)?(?:meta\s+)?import\s|module\s*$|prelude\s*$)")
URL = re.compile(r"https?://")
# A recursive removal that is not IDEiL's own (`Ideil.Rt.IO.removeAll`, which follows no link).
REMOVAL = re.compile(r"(?<![\w'])(?:removeDirAll(?:IfExists)?|IO\.FS\.withTempDir)(?![\w'!?])")
# A spawn of `rm` with a recursive flag written as a literal on the same line
# (`{ cmd := "rm", args := #["-rf", …] }`); a flag built from parts or another program is not matched.
RM_SPAWN = re.compile(r"(?<![\w'])cmd\s*:=\s*\"(?:/bin/)?rm\"[^\n]*\"-[a-zA-Z]*[rR]")
# A shell `rm` with a recursive flag, and its operands (up to the end of the command).
SHELL_RM = re.compile(r"(?:^|[\s;&|(`{])(?:/bin/)?rm\s+((?:-[a-zA-Z]+\s+)*-[a-zA-Z]*[rR][a-zA-Z]*\s+[^;&|)`#\n]*)")
# Lean identifier characters include symbols from the letter-like and mathematical alphabets.
IDENT_CHAR = re.compile(r"[\w'!?₀-ₜᵢ-ᵪ\u1f00-\u1ffe\u2100-\u214f\U0001d49c-\U0001d59f]")
# Count open namespaces and handle methods too. Require the entire printed argument to be a
# direct call on one name, as in the two wrappers and the NDJSON export in EngineMain.
RAW_PRINT_FILES = {"EngineMain.lean"}
RAW_PRINT = re.compile(rf"(?<!{IDENT_CHAR.pattern})(?:IO\.)?(?:e?print(?:ln)?|putStr(?:Ln)?|write)"
                       rf"(?!{IDENT_CHAR.pattern})")
RAW_PRINT_OK = re.compile(r"(?:IO\.)?e?print(?:ln)?\s*\(\s*"
                          r"(?:(?:Ideil\.Term\.)?Screen\.safeLines|jsonEscapeHigh)"
                          rf"\s+{IDENT_CHAR.pattern}+\s*\)\s*(?:--.*)?$")
# The files that may still call the toolchain's recursive removal, each with why.
REMOVAL_ALLOWED = {
    "proofs/ProofsCheck.lean": "the proofs check imports only Lean's own modules (proofs/lakefile.lean), "
                               "so it cannot call IDEiL's runtime; it removes only the fresh temporary "
                               "folders it made and two fixed names in its own working folder",
}
SYNTAX = [(re.compile(r"(?<!\S)\$(?!\S)"), "`$` as an operator: write `<|`"),
          (re.compile("\u03bb"), "`\u03bb`: write `fun`"),
          (re.compile(r"^\s*by\s*$"), "`by` alone on a line: end the line before with it")]
EXCLUDED = ("tests/", "vendor/", ".lake/")
# Generated files: checked like any other, but never edited by --fix-safe (their sync checks
# compare them with the generator's output): the generator is fixed instead.
GENERATED = {
    "Ideil/Lang/AbbrevTable.lean": "scripts/gen-abbrev.py",
    "Ideil/UI/ThemeVsCode.lean": "scripts/gen-theme-vscode.py",
    "Ideil/UI/Codicon.lean": "scripts/gen-codicons.py",
    "Ideil/Core/CaseFold.lean": "scripts/gen-casefold.py",
    "manual/Manual/NonLean.lean": "scripts/purity-doc.py chapter",
}
# The groups of paths a run can be limited to (`--group NAME`); the first group whose entry
# matches a file owns it, so `ui` is "the rest of Ideil/UI".
GROUPS = [
    ("core", ["Ideil/Core/", "Ideil/Edit/", "Ideil/Lang/", "Ideil/Term/", "Ideil/Rt/",
             "Ideil/Kernel/"]),
    ("engine", ["Ideil/Engine/", "Ideil/Engine.lean", "Ideil/Project/", "EngineMain.lean",
             "Main.lean", "Ideil.lean"]),
    ("ui-views", ["Ideil/UI/Run*.lean", "Ideil/UI/Px*.lean", "Ideil/UI/Theme*.lean",
             "Ideil/UI/ColorPicker.lean", "Ideil/UI/VM/"]),
    ("ui", ["Ideil/UI/"]),
    ("gui", ["IdeilGui/", "IdeilGui.lean", "lakefile.lean"]),
    ("tests", ["LeanTests/"]),
    ("manual", ["manual/"]),
]
# Rules in report order; True when --fix-safe can fix every violation of the rule (some
# violations of a rule are fixable and others not: those say so in their message).
RULES = [
    ("header", True), ("module-doc", False), ("line-length", False), ("ticket", False),
    ("trailing-ws", True), ("tab", True), ("final-newline", True), ("crlf", True),
    ("blank-lines", True), ("syntax", False), ("removal", False), ("raw-print", False),
    ("doc", False),
]
# Rules that fail the gate in every checked file, not only under scripts/style-enforced.txt.
ALWAYS = {"removal", "raw-print"}

EXPLAIN = {
    "header": """header: the file starts with this four-line block (docs/STYLE.md "File header"):
  /-
  Released under Apache 2.0 license as described in the file LICENSE.
  Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
  -/
The authors line may also be exactly one of:
  Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
  Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
Keep existing credits. Check the authors after --fix-safe inserts a missing header.
The block is followed directly by the imports (`import`, `module`, `public import`, ...), or by a blank line
and the module docstring when there are no imports. Generated files (AbbrevTable, ThemeVsCode,
Codicon, CaseFold, the manual's NonLean chapter) get it from their generator; --fix-safe skips them.
There is no copyright line. --fix-safe inserts the block when the file has none, and rewrites a
header with a copyright line ("Copyright (c) 2026 Eric Vergo. All rights reserved.") into it; any
other block that differs (another name, a stray line) is reported as malformed and must be
corrected by hand.""",
    "module-doc": """module-doc: the first thing after the imports is the module docstring, opening with a
level-1 Markdown title (docs/STYLE.md "Module docstring"):
  /-!
  # Text buffer

  A buffer is an array of lines (never empty) plus a cursor. ...

  ## Main definitions
  * `Buffer`: ...

  ## Implementation notes
  ...
  -/
Only blank lines may come between the imports and `/-!`; `open`, `namespace`, `set_option` and
`--` comments come after it. The check is mechanical (`/-!` first, `# ` title first inside);
what the docstring says is the checklist in docs/STYLE.md. A Verso document (a file with a
`#doc` command, under manual/) is exempt: its `#doc` title is the module's title.""",
    "line-length": """line-length: no line is longer than 100 characters (Unicode codepoints, as Lean counts
columns). A line containing a URL (http:// or https://) and an import line are exempt, as in
Mathlib. Break after an operator or `:=`, indent continuation lines 4 spaces (2 inside a
`do` block or a term argument), split long string literals with a string gap (`\\` at the end
of the line continues the literal on the next, dropping the next line's indentation), and
rewrap long comments. Never by --fix-safe: rewrapping is a reviewed edit.""",
    "ticket": """ticket: no internal ticket or history reference in a comment, docstring, module docstring
or Verso text: """ + rot('JC' '6-P' '1, JC-14, DN' '8-303, DN-1, HFE' '3, IVF-2, G' '5-..., S-3, S-N, "ebhaq 5"') + """. Say
what the code does and why, in present tense; the history stays in git log.
  before: -- """ + rot("ebhaq 5 S-3 (DN" "8-302)") + """: summed wheel, in order
  after:  -- The wheel deltas of one frame are summed, in arrival order, so a fast flick
          -- scrolls as far as the trackpad moved.
String literals are not checked (test check names keep their ids). In a module docstring
(only there), a path to a document under docs/ may name its file (`docs/design/<topic>.md`)
in a "References" section. Never by --fix-safe.""",
    "trailing-ws": """trailing-ws: no space or tab at the end of a line. --fix-safe strips it, except on a line
that ends inside a string literal, where the whitespace is part of the string's value: rewrite
that literal by hand (an escape such as `\\x20`, or a string gap).""",
    "tab": """tab: no tab character. Lean does not accept tabs as indentation, so a tab can only be in a
comment or a string literal. --fix-safe expands a tab in a comment to spaces (tab stops of 8);
a tab in a string literal must become the escape `\\t` by hand (it is part of the value).""",
    "final-newline": """final-newline: the file ends with exactly one newline: none missing, no blank lines after
the last line. --fix-safe fixes both.""",
    "crlf": """crlf: lines end with LF, not CRLF. --fix-safe removes the CR outside string literals; one
inside a string literal is part of its value and is reported for a hand fix.""",
    "blank-lines": """blank-lines: at most one blank line in a row (Mathlib: declarations are separated by a
single blank line). --fix-safe removes the extra ones, except inside a string literal. Verso
text (after `#doc`) is exempt: a code block there may hold blank lines on purpose.""",
    "syntax": """syntax: three spellings Mathlib and Lean core no longer write, checked in code only:
`$` as an operator (write `<|`), `λ` (write `fun`), and `by` alone on a line (put it at the end
of the line before: `theorem foo : p := by`). Not by --fix-safe.""",
    "raw-print": """raw-print: in the engine program (`EngineMain.lean`), whose lines go to the user's
terminal, nothing is printed to the standard output or error but through `printSafe` or
`eprintSafe`, which pass the text through `Screen.safeLines` (docs/SECURITY.md S-10, S-14): a
name in a goal, a message or a path can hold an escape sequence. A print is `println`, `eprintln`,
`print` or `eprint` (with `IO.` or bare, as after `open IO`) or a handle's `putStr`, `putStrLn`
or `write`. Use a direct call such as `IO.println (Ideil.Term.Screen.safeLines s)` in the two
helpers or `IO.print (jsonEscapeHigh nd)` for the NDJSON export. The rule requires one name as
the helper argument and the closing parenthesis at the end of the line before any line comment.
This is a text check. It cannot check which definition a name denotes.
  before: IO.println s!"{name}: {msg}"
  after:  printSafe s!"{name}: {msg}"
Not found by this rule: a print through a function of another module (the engine program's own
lines are checked, not what it calls), a print under another name (a local alias of `println`,
a stream kept in a variable and written by a helper), a child process that writes to the
inherited terminal, and a print that a macro or `#eval` makes.
""",
    "doc": """doc: every public declaration has a docstring (docs/STYLE.md "Docstrings"). Checked by
`lake exe ideil-doc-check` on the built environment, not by this script; `--doc` merges its rows.
Public: written in the source and not `private`. Exempt: theorems, instances, `deriving` output,
recursors and other generated declarations, a structure's `mk`, `extends` projections, `where`
and `let rec` helpers. Checked: def, abbrev, opaque, partial def, axiom, initialize refs,
inductive, structure, class, constructors, fields. A one-line docstring is a sentence that says
what the declaration is or returns, not how:
  before: def clampTo (lo hi n : Nat) : Nat := ...
  after:  /-- `n` limited to the range `lo ... hi` (`lo` when the range is empty). -/
          def clampTo (lo hi n : Nat) : Nat := ...
Helpers that only their own file uses become `private` instead (and need no docstring).""",
    "comments": """comments (checklist, not machine-checked): a comment explains the code to a reader who
knows Lean but not IDEiL's history. It says why (a constraint, an invariant, a platform quirk,
the case a branch handles), not who changed what when. Present tense; no ticket ids; no
"now", "new", """ + rot('"hfrq gb"') + """, "was", "fixed"; no commented-out code. Keep a comment's facts (the
macOS quirk, the measured number, the reason for an odd order) and drop its history.
  before: -- """ + rot("JC" "5-G" "1o") + """: the scripted GUI's page queries (a test hook)
  after:  -- Page queries for the scripted GUI tests: a test hook, never called by the editor.
  before: -- """ + rot("ebhaq 6 O" "4: Ynxr qbrf abg genpx gurz vgfrys, fb n urnqre-bayl punatr hfrq gb yrnir") + """
          -- stale objects
  after:  -- Lake does not track `#include`d headers, so they are added to the trace here: a
          -- change to a header alone rebuilds the objects that include it.""",
    "removal": """removal: a folder tree is removed only with `Ideil.Rt.IO.removeAll` (docs/SECURITY.md,
"Recursive removals"), never with the toolchain's `IO.FS.removeDirAll`, in every checked file (the
product, the tests, the tools), not only the enforced ones. `removeAll` removes a symbolic link
itself wherever it is in the tree (the removed path included) and works through open folder
descriptors, so a link planted in the tree, or put in the place of a folder while the removal runs,
never sends it outside. The forms refused: `removeDirAll`, `removeDirAllIfExists`, `IO.FS.withTempDir`
(its cleanup removes the folder recursively) and a spawn of `rm` (`cmd := "rm"` or `"/bin/rm"`) with a
recursive flag written as a literal on the same line (`"-rf"`). It is a match on the text: a flag built
from parts, a flag on another line or another program that removes a tree (`find … -delete`) is not
matched; the reach gate (`lake exe ideil-reach check`) fails on such a process start in a declaration
that its list does not name. Checked in code only: a docstring or comment may name the call. The
tracked Lean files under tests/ are checked too. A file that cannot import IDEiL's runtime is listed
in REMOVAL_ALLOWED with its reason. In
every tracked shell script, no operand of a recursive `rm` ends in `/`, `/.` or `/..`: such an
operand names what a link at that path points to.
  before: try IO.FS.removeDirAll dir catch _ => pure ()
  after:  try Ideil.Rt.IO.removeAll dir catch _ => pure ()
Not by --fix-safe.""",
    "naming": """naming (report: `lake exe ideil-doc-check --naming`): types (`inductive`, `structure`,
`class`, a `def` whose value is a type) are UpperCamelCase; every other `def`, constructor and
field is lowerCamelCase; theorems are snake_case; `?` suffix for an `Option` result; `is`/`has`
prefixes for `Bool` predicates (docs/STYLE.md "Naming"). A rename moves every call site.""",
}
EXPLAIN["all"] = "\n\n".join(EXPLAIN[k] for k in EXPLAIN)

# Character classes of the scanner.
CODE, STRING, COMMENT, DOC, MODDOC, PROSE = range(6)
CHAR_LIT = re.compile(r"'(?:\\(?:u\{[0-9a-fA-F]+\}|x[0-9a-fA-F]{2}|.)|[^\\'\n])'")
RAW_START = re.compile(r"r(#*)\"")
CODE_STOP = re.compile(r"--|/-|\"|'|r#*\"|[{}]")


def scan(text):
    """A class (CODE, STRING, COMMENT, DOC, MODDOC, PROSE) for every character of a Lean file.
    Nested block comments, escapes, raw strings, char literals and the `{...}` holes of
    interpolated strings (`s!"..."`, `m!"..."`, `f!"..."`) are followed; after a Verso `#doc`
    line everything is PROSE."""
    n = len(text)
    cls = bytearray(n)
    verso = re.search(r"(?m)^#doc\b.*$", text)
    limit = verso.end() if verso else n
    if verso:
        cls[limit:] = bytes([PROSE]) * (n - limit)

    def string(i, interp):
        """Scans a string literal whose opening quote is at i; returns the index after it."""
        j = i + 1
        while j < limit:
            c = text[j]
            if c == "\\":
                j += 2
                continue
            if c == '"':
                cls[i:j + 1] = bytes([STRING]) * (j + 1 - i)
                return j + 1
            if c == "{" and interp:
                cls[i:j + 1] = bytes([STRING]) * (j + 1 - i)
                j = code(j + 1, stop_brace=True)
                i = j
                continue
            j += 1
        cls[i:limit] = bytes([STRING]) * (limit - i)
        return limit

    def code(i, stop_brace=False):
        """Scans code from i (to the matching `}` of an interpolation hole when stop_brace);
        returns the index where it stopped."""
        depth = 0
        while i < limit:
            m = CODE_STOP.search(text, i, limit)
            if not m:
                return limit
            j, tok = m.start(), m.group()
            if tok == "--":
                e = text.find("\n", j, limit)
                e = limit if e < 0 else e
                cls[j:e] = bytes([COMMENT]) * (e - j)
                i = e
            elif tok == "/-":
                kind = DOC if text.startswith("/--", j) else MODDOC if text.startswith("/-!", j) \
                    else COMMENT
                k, nest = j + 2, 1
                while k < limit and nest:
                    if text.startswith("/-", k):
                        nest, k = nest + 1, k + 2
                    elif text.startswith("-/", k):
                        nest, k = nest - 1, k + 2
                    else:
                        k += 1
                cls[j:k] = bytes([kind]) * (k - j)
                i = k
            elif tok == '"':
                i = string(j, j > 0 and text[j - 1] == "!")
            elif tok == "'":
                cm = CHAR_LIT.match(text, j)
                if cm and not (j > 0 and IDENT_CHAR.match(text[j - 1])):
                    cls[j:cm.end()] = bytes([STRING]) * (cm.end() - j)
                    i = cm.end()
                else:
                    i = j + 1
            elif tok.startswith("r"):
                if j > 0 and IDENT_CHAR.match(text[j - 1]):
                    i = j + 1
                    continue
                close = '"' + "#" * (len(tok) - 2)
                e = text.find(close, m.end(), limit)
                e = limit if e < 0 else e + len(close)
                cls[j:e] = bytes([STRING]) * (e - j)
                i = e
            elif tok == "{":
                depth += 1
                i = j + 1
            else:
                if stop_brace and depth == 0:
                    cls[j] = STRING
                    return j + 1
                depth -= 1
                i = j + 1
        return limit

    code(0)
    return cls


class Violation:
    """One problem: where it is, which rule, what to do, and whether --fix-safe fixes it."""

    def __init__(self, path, line, col, rule, msg, fixable):
        """A violation of `rule` at 1-based `line` / `col` of `path`."""
        self.path, self.line, self.col, self.rule, self.msg, self.fixable = \
            path, line, col, rule, msg, fixable

    def __str__(self):
        """The `file:line:col: rule: message` form every mode prints."""
        fix = " [--fix-safe]" if self.fixable else ""
        return f"{self.path}:{self.line}:{self.col}: {self.rule}: {self.msg}{fix}"


def line_starts(text):
    """The offset of the first character of every line."""
    starts = [0]
    for m in re.finditer("\n", text):
        starts.append(m.end())
    return starts


def header_attempt(lines):
    """Whether the file opens with a plain block comment that names a copyright or the licence
    (a header that is there but wrong, as opposed to none)."""
    if not lines or not lines[0].startswith("/-") or lines[0].startswith(("/--", "/-!")):
        return False
    for l in lines[:12]:
        if "Copyright" in l or "Released under" in l:
            return True
        if "-/" in l:
            return False
    return False


def check_header(path, lines):
    """The header rule; returns (violations, index of the first line after the header)."""
    if lines[:4] in HEADERS:
        return [], 4
    if lines[:5] in OLD_HEADERS:
        return [Violation(path, 1, 1, "header", "a header with a copyright line (it must "
                          "be exactly the four lines of --explain header)", True)], 5
    if header_attempt(lines):
        return [Violation(path, 1, 1, "header", "malformed header (it must be exactly "
                          "the four lines of --explain header)", False)], 0
    return [Violation(path, 1, 1, "header", "missing header", True)], 0


def check_module_doc(path, text, lines, start):
    """The module-doc rule: after the header and imports, `/-!` with a `# Title` first."""
    if re.search(r"(?m)^#doc\b", text):
        return []
    i = start
    if start == 0 and lines and lines[0].startswith("/-") and not lines[0].startswith("/-!"):
        while i < len(lines) and "-/" not in lines[i]:
            i += 1
        i += 1
    while i < len(lines) and (not lines[i].strip() or HEADER_LINE.match(lines[i])):
        i += 1
    if i >= len(lines) or not lines[i].startswith("/-!"):
        where = i + 1 if i < len(lines) else len(lines)
        return [Violation(path, where, 1, "module-doc", "no module docstring: the first thing after "
                          "the imports must be `/-!` with a `# Title`", False)]
    body = lines[i][3:]
    j = i
    while not body.strip() and j + 1 < len(lines):
        j += 1
        body = lines[j]
    if not re.match(r"\s*# \S", body):
        return [Violation(path, j + 1, 1, "module-doc", "the module docstring does not open with a "
                          "level-1 title (`# Title`)", False)]
    # a second untitled `/-!` right after it is a leftover module docstring (a section block
    # opens with a `##` / `###` heading)
    k = i
    while k < len(lines) and "-/" not in (lines[k][3:] if k == i else lines[k]):
        k += 1
    k += 1
    while k < len(lines) and not lines[k].strip():
        k += 1
    if k < len(lines) and lines[k].startswith("/-!"):
        rest = lines[k][3:].strip()
        if not rest.startswith("#"):
            return [Violation(path, k + 1, 1, "module-doc", "a second module docstring: merge it "
                              "into the first, or give the section a `##` heading", False)]
    return []


def check_text(path, text):
    """Every text rule of one file (all but `doc`), in line order."""
    out = []
    cls = scan(text)
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines = lines[:-1]
    hv, start = check_header(path, lines)
    out += hv
    out += check_module_doc(path, text, lines, start)
    starts = line_starts(text)
    last = max((i for i, l in enumerate(lines) if l.strip("\r \t")), default=0)
    for ln, line in enumerate(lines):
        off = starts[ln]
        body = line[:-1] if line.endswith("\r") else line
        if line.endswith("\r"):
            in_str = cls[off + len(line) - 1] == STRING
            out.append(Violation(path, ln + 1, len(line), "crlf", "CRLF line ending"
                                 + (" inside a string literal" if in_str else ""), not in_str))
        if len(body) > MAX_COLS and not URL.search(body) and not HEADER_LINE.match(body):
            out.append(Violation(path, ln + 1, MAX_COLS + 1, "line-length",
                                 f"{len(body)} characters (limit {MAX_COLS})", False))
        stripped = body.rstrip(" \t")
        if stripped != body:
            in_str = cls[off + len(body) - 1] == STRING
            out.append(Violation(path, ln + 1, len(stripped) + 1, "trailing-ws",
                                 "trailing whitespace" + (" inside a string literal (part of its "
                                                          "value: fix by hand)" if in_str else ""),
                                 not in_str))
        for m in re.finditer("\t", body):
            in_str = cls[off + m.start()] == STRING
            out.append(Violation(path, ln + 1, m.start() + 1, "tab",
                                 "tab in a string literal (write \\t)" if in_str else "tab",
                                 not in_str))
            break
        if not body.strip() and 0 < ln < last and not lines[ln - 1].strip("\r \t") and \
                cls[off - 1] not in (STRING, PROSE):
            out.append(Violation(path, ln + 1, 1, "blank-lines", "more than one blank line in a row",
                                 True))
        if path not in REMOVAL_ALLOWED:
            for m in list(REMOVAL.finditer(body)) + list(RM_SPAWN.finditer(body)):
                if cls[off + m.start()] == CODE:
                    out.append(Violation(path, ln + 1, m.start() + 1, "removal",
                                         "a recursive removal outside IDEiL's runtime: use "
                                         "`Ideil.Rt.IO.removeAll`, which follows no link", False))
        if path in RAW_PRINT_FILES:
            for m in RAW_PRINT.finditer(body):
                if cls[off + m.start()] == CODE and not RAW_PRINT_OK.match(body, m.start()):
                    out.append(Violation(path, ln + 1, m.start() + 1, "raw-print",
                                         "a print in the engine program: use `printSafe` or "
                                         "`eprintSafe` (`Screen.safeLines`)", False))
                    break
        for pat, why in SYNTAX:
            for m in pat.finditer(body):
                at = m.start() + len(m.group()) - len(m.group().lstrip())
                if cls[off + at] == CODE:
                    out.append(Violation(path, ln + 1, at + 1, "syntax", why, False))
        for m in sorted(list(TICKET.finditer(body)) + list(TICKET_BARE.finditer(body)),
                        key=lambda m: m.start()):
            c = cls[off + m.start()]
            if c not in (COMMENT, DOC, MODDOC, PROSE):
                continue
            if c == MODDOC:
                a = body.rfind(" ", 0, m.start()) + 1
                b = body.find(" ", m.end())
                token = body[a:] if b < 0 else body[a:b]
                if "docs/" in token:
                    continue
            out.append(Violation(path, ln + 1, m.start() + 1, "ticket",
                                 f"ticket reference `{m.group()}` in a "
                                 + {COMMENT: "comment", DOC: "docstring", MODDOC: "`/-!` comment",
                                    PROSE: "Verso text"}[c], False))
    if text and not text.endswith("\n"):
        out.append(Violation(path, len(lines), 1, "final-newline", "no newline at the end of the file",
                             True))
    elif text.endswith("\n\n"):
        out.append(Violation(path, len(lines), 1, "final-newline", "blank lines at the end of the file",
                             True))
    return out


def shell_slash(path, text):
    """The `removal` rule in a shell script: no operand of a recursive `rm` ends in `/`, `/.` or `/..`
    (such an operand names what a link at that path points to, so the link's target would be
    removed). Comment lines are skipped."""
    out = []
    for ln, line in enumerate(text.split("\n")):
        if line.lstrip().startswith("#"):
            continue
        for m in SHELL_RM.finditer(line):
            for tok in m.group(1).split()[1:]:
                bare = tok.strip("\"'")
                if bare.endswith(("/", "/.", "/..")) and not tok.startswith("-"):
                    out.append(Violation(path, ln + 1, m.start(1) + 1, "removal",
                                         f"`rm -r` operand `{tok}` ends in a slash, `.` or `..`: it "
                                         "would remove what a link there names; drop the ending",
                                         False))
    return out


def removal_extra(root):
    """The `removal` rule outside the files of `lean_files`: the tracked Lean files under tests/
    and every tracked shell script (`shell_slash`)."""
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", "tests/*.lean", "*.sh"],
                             capture_output=True, text=True, check=True).stdout
        files = [f for f in out.split("\0") if f]
        if not files and not os.path.isdir(os.path.join(root, ".git")):
            raise subprocess.CalledProcessError(1, "git")
    except (subprocess.CalledProcessError, FileNotFoundError):
        files = []
        for d, dirs, names in os.walk(root):
            dirs[:] = [x for x in dirs if not x.startswith(".")]
            for nm in names:
                rel = os.path.relpath(os.path.join(d, nm), root).replace(os.sep, "/")
                if nm.endswith(".sh") or (rel.startswith("tests/") and nm.endswith(".lean")):
                    files.append(rel)
    files = sorted(f for f in files if not f.startswith(("vendor/", ".lake/")))
    vs = []
    for f in files:
        text = read(root, f)
        if f.endswith(".sh"):
            vs += shell_slash(f, text)
        elif f not in REMOVAL_ALLOWED:
            vs += [v for v in check_text(f, text) if v.rule == "removal"]
    return vs


def fix_safe(text):
    """The text with every mechanical fix applied: header inserted when missing, CR / trailing
    whitespace / tabs removed outside string literals, exactly one final newline. Never
    touches a character inside a string literal and never moves a token."""
    cls = scan(text)
    out = []
    starts = line_starts(text)
    lines = text.split("\n")
    for ln, line in enumerate(lines):
        off = starts[ln]
        cr = line.endswith("\r") and cls[off + len(line) - 1] != STRING
        body = line[:-1] if cr else line
        stripped = body.rstrip(" \t")
        if stripped != body and body and cls[off + len(body) - 1] != STRING:
            body = stripped
        if "\t" in body:
            col, buf = 0, []
            for k, ch in enumerate(body):
                if ch == "\t" and cls[off + k] != STRING:
                    pad = 8 - col % 8
                    buf.append(" " * pad)
                    col += pad
                else:
                    buf.append(ch)
                    col += 1
            body = "".join(buf)
        if body.strip(" \t") == "" and out and out[-1] == "" and ln > 0 and \
                cls[off - 1] not in (STRING, PROSE):
            continue
        out.append(body)
    while len(out) > 1 and out[-1] == "" and out[-2] == "":
        out.pop()
    new = "\n".join(out)
    if new and not new.endswith("\n"):
        new += "\n"
    lines = new.split("\n")
    if lines[:5] in OLD_HEADERS:
        new = "\n".join(HEADER + lines[5:])
    elif lines[:4] not in HEADERS and not header_attempt(lines):
        first = next((l for l in lines if l.strip()), "")
        sep = [] if HEADER_LINE.match(first) else [""]
        while lines and lines[0] == "" and len(lines) > 1:
            lines.pop(0)
        new = "\n".join(HEADER + sep + lines)
    return new


def glob_re(pattern):
    """A regex for a selector glob (`**` any path, `*` within one segment)."""
    out, i = "", 0
    while i < len(pattern):
        if pattern.startswith("**", i):
            out, i = out + ".*", i + 2
        elif pattern[i] == "*":
            out, i = out + "[^/]*", i + 1
        else:
            out, i = out + re.escape(pattern[i]), i + 1
    return re.compile("^" + out + "$")


def under(entry, path):
    """Whether repository path `path` falls under a selector entry (directory, glob, file)."""
    if entry.endswith("/"):
        return path.startswith(entry)
    return bool(glob_re(entry).match(path))


def group_of(path):
    """The group that owns `path` (first match in GROUPS), or "other"."""
    for name, entries in GROUPS:
        if any(under(e, path) for e in entries):
            return name
    return "other"


def lean_files(root):
    """The checked files of a tree: tracked `.lean` files (every `.lean` file when the tree is
    not a git work tree), minus tests/ and vendor/."""
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", "*.lean"],
                             capture_output=True, text=True, check=True).stdout
        files = [f for f in out.split("\0") if f]
        if not files and not os.path.isdir(os.path.join(root, ".git")):
            raise subprocess.CalledProcessError(1, "git")
    except (subprocess.CalledProcessError, FileNotFoundError):
        files = []
        for d, dirs, names in os.walk(root):
            dirs[:] = [x for x in dirs if not x.startswith(".")]
            for nm in names:
                if nm.endswith(".lean"):
                    files.append(os.path.relpath(os.path.join(d, nm), root).replace(os.sep, "/"))
    return sorted(f for f in files if not f.startswith(EXCLUDED))


def enforced_entries(root):
    """The entries of scripts/style-enforced.txt (`#` comments and blank lines skipped)."""
    path = os.path.join(root, ENFORCED)
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as fh:
        return [l.split("#")[0].strip() for l in fh if l.split("#")[0].strip()]


def read(root, path):
    """A file's text (UTF-8; undecodable bytes replaced, so a broken file is still checked)."""
    with open(os.path.join(root, path), encoding="utf-8", errors="replace", newline="") as fh:
        return fh.read()


def doc_rows(root):
    """The `doc` violations from `lake exe ideil-doc-check --tsv` (empty, with a note on stderr,
    when it cannot run: it needs a build)."""
    tc = home_isolate.toolchain_dir()  # the checkout's toolchain by full path, never elan's choice
    if tc is None:
        print(f"style-check: --doc: {home_isolate.toolchain_name()} is not installed", file=sys.stderr)
        return []
    lake = os.path.join(tc, "bin", "lake")
    try:
        p = subprocess.run([lake, "exe", "ideil-doc-check", "--tsv"], cwd=root,
                           capture_output=True, text=True, timeout=600)
    except (OSError, subprocess.TimeoutExpired) as e:
        print(f"style-check: --doc: ideil-doc-check did not run ({e})", file=sys.stderr)
        return []
    if p.returncode != 0:
        print(f"style-check: --doc: ideil-doc-check failed: {p.stderr.strip()[-400:]}",
              file=sys.stderr)
        return []
    out = []
    for row in p.stdout.splitlines()[1:]:
        f = row.split("\t")
        if len(f) == 7 and f[5] == "no":
            out.append(Violation(f[0], int(f[1]), 1, "doc",
                                 f"undocumented public {f[4]} `{f[3]}`", False))
    return out


def select(files, sels):
    """The files matching any selector (a path entry or ("group", NAME)); all when none."""
    if not sels:
        return files
    out = []
    for f in files:
        for s in sels:
            if (isinstance(s, tuple) and group_of(f) == s[1]) or \
                    (not isinstance(s, tuple) and (under(s, f) or f == s.rstrip("/"))):
                out.append(f)
                break
    return out


def collect(root, files, with_doc=False):
    """Every violation of `files` (and the doc-check's, filtered to them, when with_doc)."""
    out = []
    for f in files:
        out += check_text(f, read(root, f))
    if with_doc:
        keep = set(files)
        out += [v for v in doc_rows(root) if v.path in keep]
    for v in out:
        if v.path in GENERATED:
            v.fixable = False
            v.msg += f" (generated by {GENERATED[v.path]}: fix the generator)"
    out.sort(key=lambda v: (v.path, v.line, v.col))
    return out


def report(root, files, vs, markdown=False):
    """Prints counts per rule and group, files with any violation per group, and the files
    with the most violations."""
    pkgs = [p for p, _ in GROUPS] + ["other"]
    per = {(r, p): 0 for r, _ in RULES for p in pkgs}
    per_file_rule = {}
    nfiles = {p: 0 for p in pkgs}
    for f in files:
        nfiles[group_of(f)] += 1
    for v in vs:
        per[(v.rule, group_of(v.path))] += 1
        per_file_rule.setdefault(v.path, {}).setdefault(v.rule, 0)
        per_file_rule[v.path][v.rule] += 1
    used = [p for p in pkgs if nfiles[p]]
    rules = [r for r, _ in RULES if r != "doc" or any(v.rule == "doc" for v in vs)]
    if markdown:
        print("| rule | " + " | ".join(used) + " | total |")
        print("|---|" + "---:|" * (len(used) + 1))
    else:
        print("== violations per rule and group")
        print(f"{'rule':<14}" + "".join(f"{p:>8}" for p in used) + f"{'total':>8}")
    for r in rules:
        row = [per[(r, p)] for p in used]
        if markdown:
            print(f"| {r} | " + " | ".join(str(x) for x in row) + f" | {sum(row)} |")
        else:
            print(f"{r:<14}" + "".join(f"{x:>8}" for x in row) + f"{sum(row):>8}")
    withany = {p: 0 for p in pkgs}
    for f in per_file_rule:
        withany[group_of(f)] += 1
    if markdown:
        print("| files with any / files | " + " | ".join(f"{withany[p]} / {nfiles[p]}" for p in used)
              + f" | {len(per_file_rule)} / {len(files)} |")
    else:
        print(f"{'files':<14}" + "".join(f"{str(withany[p]) + '/' + str(nfiles[p]):>8}"
                                         for p in used)
              + f"{str(len(per_file_rule)) + '/' + str(len(files)):>8}")
    top = sorted(per_file_rule.items(), key=lambda kv: -sum(kv[1].values()))[:15]
    print("\n== files with the most violations" if not markdown else "")
    for f, rs in top:
        detail = ", ".join(f"{r} {n}" for r, n in sorted(rs.items(), key=lambda x: -x[1]))
        print(f"{sum(rs.values()):>6}  {f}  ({detail})" if not markdown else
              f"* `{f}`: {sum(rs.values())} ({detail})")


def parse_sels(args):
    """Splits the selector arguments into path entries and ("group", NAME) pairs."""
    sels, i = [], 0
    while i < len(args):
        if args[i] == "--group":
            if i + 1 >= len(args) or args[i + 1] not in [p for p, _ in GROUPS]:
                raise ValueError("--group needs one of " + ", ".join(p for p, _ in GROUPS))
            sels.append(("group", args[i + 1]))
            i += 2
        elif args[i].startswith("--"):
            raise ValueError(f"unknown option {args[i]}")
        else:
            sels.append(args[i])
            i += 1
    return sels


def main(argv, root=ROOT, out=None):
    """The command line (see the module docstring); returns the exit status."""
    flags = {"--doc": False, "--markdown": False}
    args = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in flags:
            flags[a] = True
        elif a == "--root":
            if i + 1 >= len(argv):
                print("style-check: --root needs a directory", file=sys.stderr)
                return 2
            root = os.path.abspath(argv[i + 1])
            i += 1
        else:
            args.append(a)
        i += 1
    mode = args[0] if args and args[0] in ("--list", "--enforce", "--fix-safe", "--explain",
                                           "--selftest", "--report", "-h", "--help") else "--report"
    rest = args[1:] if args and args[0] == mode else args
    if mode in ("-h", "--help"):
        print(__doc__.split("\n\n")[1])
        return 0
    if mode == "--explain":
        if len(rest) != 1 or rest[0] not in EXPLAIN:
            print("style-check: --explain one of: " + ", ".join(EXPLAIN), file=sys.stderr)
            return 2
        print(EXPLAIN[rest[0]])
        return 0
    if mode == "--selftest":
        return selftest()
    try:
        sels = parse_sels(rest)
    except ValueError as e:
        print(f"style-check: {e}", file=sys.stderr)
        return 2
    files = lean_files(root)
    if mode == "--fix-safe":
        if not sels:
            print("style-check: --fix-safe needs a selector (a path or --group NAME)",
                  file=sys.stderr)
            return 2
        changed = 0
        for f in select(files, sels):
            if f in GENERATED:
                print(f"skipped {f}: generated by {GENERATED[f]} (fix the generator)")
                continue
            old = read(root, f)
            new = fix_safe(old)
            if new != old:
                with open(os.path.join(root, f), "w", encoding="utf-8", newline="") as fh:
                    fh.write(new)
                changed += 1
                print(f"fixed {f}")
        left = collect(root, select(files, sels))
        print(f"style-check --fix-safe: {changed} files changed; {len(left)} violations left "
              f"(none of them mechanical: {sum(v.fixable for v in left)} fixable)")
        return 0
    if mode in ("--list", "--enforce"):
        if mode == "--enforce" and not sels:
            sels = enforced_entries(root)
            if not sels:
                print("style-check --enforce: nothing enforced (scripts/style-enforced.txt is "
                      "empty); PASS")
                return 0
        chosen = select(files, sels)
        vs = collect(root, chosen, flags["--doc"])
        if mode == "--enforce" and not rest:
            picked = set(chosen)
            vs += [v for v in collect(root, [f for f in files if f not in picked]) if v.rule in ALWAYS]
            vs += removal_extra(root)
        for v in vs:
            print(v)
        status = "FAIL" if vs and mode == "--enforce" else "PASS"
        print(f"style-check {mode}: {len(vs)} violations in {len({v.path for v in vs})} of "
              f"{len(chosen)} files" + (f"; {status}" if mode == "--enforce" else ""))
        return 1 if status == "FAIL" else 0
    chosen = select(files, sels)
    vs = collect(root, chosen, flags["--doc"])
    report(root, chosen, vs, flags["--markdown"])
    entries = enforced_entries(root)
    enforced = select(chosen, entries) if entries else []
    bad = [v for v in vs if (v.path in set(enforced) and v.rule != "doc") or v.rule in ALWAYS]
    if not sels:
        bad += removal_extra(root)
    print()
    for v in bad:
        print(v)
    print(f"style-check: {len(vs)} violations in {len({v.path for v in vs})} of {len(chosen)} "
          f"files ({sum(v.fixable for v in vs)} fixable by --fix-safe); enforced: "
          f"{len(entries)} entries, {len(enforced)} files, {len(bad)} violations; "
          + ("FAIL" if bad else "PASS"))
    return 1 if bad else 0


# --- self-test ------------------------------------------------------------------------------

CLEAN = "\n".join(HEADER) + """
import Ideil.Core.Text

/-!
# A clean fixture

Nothing here breaks a rule, though it tries: a URL line may be long, strings may hold anything.

## References
* `docs/design/gates.md`: a document path in the module docstring is allowed.
-/

namespace Fixture

/-- A string holding lookalikes of comments and of ticket ids. -/
def s : String := "-- not a comment /- nor this @ID@ @ROUND@ -/"

/-- Char literals that look like quotes, and an interpolation holding a string. -/
def t (n : Nat) : String := s!"{'"'} {toString n ++ "}"} {'\\''} {n}"

/-- A raw string, and a string with blank lines and `$`, `λ`, `by` inside. -/
def u : String := r#"a "quoted" -- part"#

/-- Comments may say `$`, λ and
by
-/
def w : String := "a


$ λ
  by
b"

-- Shift-F6 and F12 are keys, an M2 Ultra is a machine, (x) and (F1) are not references,
-- docs/QA-GUI.md is a file name, `QA2Test` a class.
-- See https://example.com/a/very/long/path/that/goes/on/and/on/and/on/and/on/and/on/and/on/x
/- A nested /- block -/ comment. -/
def v (x' : Nat) : Nat := x' + 1

end Fixture
""".replace("@ID@", rot("JC" "6-P" "1")).replace("@ROUND@", rot("ebhaq 5"))

DIRTY = {
    # rule -> (file text, expected rules)
    "header": ("import Foo\n\n/-!\n# T\n-/\n", {"header"}),
    "header-old": ("\n".join(OLD_HEADERS[0]) + "\nimport Foo\n\n/-!\n# T\n-/\n", {"header"}),
    "header-malformed": ("/-\nCopyright (c) 2025 Someone. All rights reserved.\n-/\n\n/-!\n# T\n-/\n",
                         {"header"}),
    "module-doc": ("\n".join(HEADER) + "\nimport Foo\n\nnamespace X\nend X\n", {"module-doc"}),
    "module-doc-title": ("\n".join(HEADER) + "\n\n/-! No title here. -/\n", {"module-doc"}),
    "module-doc-late": ("\n".join(HEADER) + "\nimport Foo\nopen Foo\n/-!\n# T\n-/\n",
                        {"module-doc"}),
    "module-doc-second": ("\n".join(HEADER) + "\n\n/-!\n# T\n\nText.\n-/\n\n/-! Leftover. -/\n",
                          {"module-doc"}),
    "line-length": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x : Nat := " + "1 + " * 30 + "1\n",
                    {"line-length"}),
    "ticket-comment": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n-- " + rot("ebhaq 5 S-3") + ": fixed\n",
                       {"ticket"}),
    "ticket-doc": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n/-- " + rot("DN" "8-303 (JC" "5-G" "1o)") + " -/\ndef x := 1\n",
                   {"ticket"}),
    "ticket-bare": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n-- " + rot("N" "3") + " begin\n/-- " + rot("C" "6")
                    + ": jobs. -/\ndef x := 1  -- " + rot("R" "2o") + "\n-- spans (" + rot("R" "2n") + ") here\n",
                    {"ticket"}),
    "ticket-moddoc": ("\n".join(HEADER) + "\n\n/-!\n# T (" + rot("JC" "6-P" "1") + ")\n-/\n", {"ticket"}),
    # a comment after a char literal of a quote, and after an interpolation holding a string
    "ticket-after-char": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef q := '\"' -- " + rot("ebhaq 5") + "\n",
                          {"ticket"}),
    "ticket-after-interp": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n"
                            "def r := s!\"{f \"x\"}\" -- " + rot("ebhaq 5") + "\n", {"ticket"}),
    "trailing-ws": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := 1  \n", {"trailing-ws"}),
    "trailing-ws-string": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := \"a  \nb\"\n",
                           {"trailing-ws"}),
    "tab": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n-- a\ttab\n", {"tab"}),
    "tab-string": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := \"a\tb\"\n", {"tab"}),
    "final-newline": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := 1", {"final-newline"}),
    "final-blank": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := 1\n\n\n", {"final-newline"}),
    "crlf": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := 1\r\n", {"crlf"}),
    "blank-lines": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n\n\ndef x := 1\n", {"blank-lines"}),
    "syntax-dollar": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := f $ g 1\n", {"syntax"}),
    "syntax-lambda": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x := \u03bb y => y\n", {"syntax"}),
    "syntax-by": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ntheorem x : True :=\n  by\n  trivial\n",
                  {"syntax"}),
    "removal": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x (d : System.FilePath) : IO Unit :=\n"
                "  IO.FS.removeDirAll d\n", {"removal"}),
    "removal-ifexists": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x (d : System.FilePath) : IO Unit :=\n"
                         "  Lake.removeDirAllIfExists d\n", {"removal"}),
    "removal-tempdir": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x : IO Unit :=\n"
                        "  IO.FS.withTempDir fun _ => pure ()\n", {"removal"}),
    "removal-spawn": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x : IO Unit := do\n"
                      "  discard <| IO.Process.output { cmd := \"rm\", args := #[\"-rf\", \"d\"] }\n",
                      {"removal"}),
    "removal-open": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\nopen IO.FS in\n"
                     "def x (d : System.FilePath) : IO Unit := do\n  removeDirAll d\n", {"removal"}),
    # checked as `EngineMain.lean`, the engine program
    "EngineMain": ("\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x (n : String) : IO Unit := do\n"
                   "  IO.println s!\"{n}\"\n  (← IO.getStderr).putStrLn n\n", {"raw-print"}),
}
# Fixtures --fix-safe must make clean, and one it must leave alone (the string's value).
FIXABLE = ["header", "header-old", "trailing-ws", "tab", "final-newline", "final-blank", "crlf", "blank-lines"]
UNFIXABLE = ["trailing-ws-string", "tab-string"]
VERSO = "\n".join(HEADER) + """
import VersoManual

open Verso.Genre Manual

#doc (Manual) "A Page" =>

Prose may say "quoted" things -- and a stray dash.


A code block may keep blank lines.
"""


def code_tokens(text):
    """The non-whitespace characters of a text outside comments, with string literals kept
    verbatim: what --fix-safe must never change (apart from the header it inserts)."""
    cls = scan(text)
    return "".join(c if cls[i] == STRING else ("" if c.isspace() or cls[i] in (COMMENT, DOC, MODDOC)
                                               else c) for i, c in enumerate(text))


def selftest():
    """Each dirty fixture yields exactly its rule, the clean and the Verso fixture none;
    --fix-safe fixes the mechanical ones, keeps code and strings intact and is idempotent;
    --enforce passes on a clean directory and fails on a dirty one. Returns 0 or 1."""
    fails = []

    def expect(cond, what):
        """Records a failed expectation."""
        if not cond:
            fails.append(what)

    got = check_text("Clean.lean", CLEAN)
    expect(not got, "clean fixture: " + "; ".join(map(str, got)))
    for authors in AUTHOR_LINES:
        fixture = CLEAN.replace(HEADER[2], authors)
        expect(not check_text("Authors.lean", fixture), f"refused {authors}")
        expect(fix_safe(fixture) == fixture, f"--fix-safe changed {authors}")
    for authors in ("", "Authors: GPT-6.3 Astra (OpenAI)", AUTHOR_LINES[1] + ", Claude (Anthropic)",
                    HEADER[2] + ", Other", AUTHOR_LINES[1].replace("6.3", "6"),
                    AUTHOR_LINES[2] + ", GPT-6.3 Astra (OpenAI)"):
        fixture = CLEAN.replace(HEADER[2], authors)
        expect("header" in {v.rule for v in check_text("Authors.lean", fixture)}, f"accepted {authors}")
        expect(fix_safe(fixture) == fixture, f"--fix-safe rewrote disputed credits: {authors}")
    got = check_text("manual/Page.lean", VERSO)
    expect(not got, "Verso fixture: " + "; ".join(map(str, got)))
    for name, (text, rules) in DIRTY.items():
        got = {v.rule for v in check_text(name + ".lean", text)}
        expect(got == rules, f"{name}: rules {sorted(got)}, expected {sorted(rules)}")
    got = {v.rule for v in check_text("proofs/ProofsCheck.lean", DIRTY["removal"][0])}
    expect(not got, f"removal in an allowed file: rules {sorted(got)}")
    got = {v.rule for v in check_text("Other.lean", DIRTY["EngineMain"][0])}
    expect(not got, f"a print outside the engine program: rules {sorted(got)}")
    got = len([v for v in check_text("EngineMain.lean", DIRTY["EngineMain"][0]) if v.rule == "raw-print"])
    expect(got == 2, f"raw-print: {got} violations, expected one for each print")
    helpers = "\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n/-- Not `IO.println`. -/\n" \
        "def printSafe (s : String) : IO Unit := IO.println (Ideil.Term.Screen.safeLines s)\n" \
        "def e (nd : String) : IO Unit := do\n  IO.print (jsonEscapeHigh nd)\n" \
        "def q := \"IO.println\"\n"
    got = {v.rule for v in check_text("EngineMain.lean", helpers)}
    expect(not got, f"raw-print on the helpers, the export, a docstring or a string: rules {sorted(got)}")
    gaps = "\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n" \
        "def a (s : String) : IO Unit := IO.println s  -- printed as jsonEscapeHigh would\n" \
        "open IO in\ndef b (s : String) : IO Unit := println s\n" \
        "def c (s : String) : IO Unit := do\n  (← IO.getStdout).write s.toUTF8\n" \
        "def d (s : String) : IO Unit := do\n  let h ← IO.getStdout\n  h.write s.toUTF8\n" \
        "def e (s : String) : IO Unit := do\n  let h ← IO.getStderr\n  h.putStrLn s\n"
    got = len([v for v in check_text("EngineMain.lean", gaps) if v.rule == "raw-print"])
    expect(got == 5, f"raw-print: {got} of a comment naming the escape, a bare println after "
                     f"`open IO` and three handle calls caught, expected 5")
    # A nearby helper name or a different print's safe argument cannot bless raw text.
    for expr in ("IO.println jsonEscapeHighScore", "IO.println jsonEscapeHigh",
                 "IO.print (jsonEscapeHigh' s)", "IO.print (jsonEscapeHighα s)",
                 "IO.print (jsonEscapeHigh℀ s)", "IO.print (αjsonEscapeHigh s)",
                 "IO.println (MyScreen.safeLines s)", "IO.eprintln (Screen.safeLines₁ s)",
                 "IO.println (s ++ jsonEscapeHigh s)", "IO.print (jsonEscapeHigh s ++ s)",
                 "IO.print (jsonEscapeHigh s) *> IO.println s",
                 "IO.println s *> IO.print (jsonEscapeHigh s)", "IO.«println» s",
                 "IO.println s /- Screen.safeLines s -/", "putStrLn h s"):
        got = [v for v in check_text("EngineMain.lean", expr) if v.rule == "raw-print"]
        expect(bool(got), f"raw-print missed {expr}")
    for expr in ("IO.println (Screen.safeLines α')", "IO.print (jsonEscapeHigh x₁)",
                 "IO.println℀ s", "println' s", "h.write? s", "αprintln s"):
        got = [v for v in check_text("EngineMain.lean", expr) if v.rule == "raw-print"]
        expect(not got, f"raw-print on {expr}")
    named = "\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\n/-- Not `IO.FS.removeDirAll`. -/\ndef x := 1\n"
    got = {v.rule for v in check_text("Named.lean", named)}
    expect(not got, f"removal named in a docstring: rules {sorted(got)}")
    single = "\n".join(HEADER) + "\n\n/-!\n# T\n-/\n\ndef x : IO Unit := do\n" \
        "  discard <| IO.Process.output { cmd := \"/bin/rm\", args := #[\"-f\", \"d\"] }\n"
    got = {v.rule for v in check_text("Single.lean", single)}
    expect(not got, f"rm without a recursive flag: rules {sorted(got)}")
    sh_bad = 'rm -rf "$w/link/" x\n/bin/rm -r -f "$d"/.\nfoo; rm -fr a b/..\n'
    sh_ok = 'rm -rf "$w" "$w.run"\n# rm -rf "$w/"\nrm -f a/\nrm -rf "$d"/*\n'
    expect(len(shell_slash("a.sh", sh_bad)) == 3, f"shell: {list(map(str, shell_slash('a.sh', sh_bad)))}")
    expect(not shell_slash("b.sh", sh_ok), f"shell clean: {list(map(str, shell_slash('b.sh', sh_ok)))}")
    for name in FIXABLE:
        text = DIRTY[name][0]
        fixed = fix_safe(text)
        left = check_text(name + ".lean", fixed)
        expect(not [v for v in left if v.rule == DIRTY[name][1].copy().pop()],
               f"--fix-safe {name}: still " + "; ".join(map(str, left)))
        expect(fix_safe(fixed) == fixed, f"--fix-safe {name}: not idempotent")
        body = fixed[len("\n".join(HEADER)):] if name == "header" else fixed
        if name == "header-old":
            expect(fixed.startswith("\n".join(HEADER) + "\nimport Foo\n"),
                   "--fix-safe header-old: not rewritten into the new header")
        expect(code_tokens(body) == code_tokens(text), f"--fix-safe {name}: changed code")
    for name in UNFIXABLE:
        text = DIRTY[name][0]
        expect(fix_safe(text) == text, f"--fix-safe {name}: changed a string literal")
    expect(fix_safe(CLEAN) == CLEAN, "--fix-safe changed the clean fixture")
    expect(under("Ideil/Core/", "Ideil/Core/A.lean") and not under("Ideil/Core/", "Ideil/CoreX.lean")
           and under("Ideil/UI/Run*.lean", "Ideil/UI/RunGit.lean")
           and not under("Ideil/UI/Run*.lean", "Ideil/UI/VM/RunX.lean")
           and under("Ideil/**/Run*.lean", "Ideil/UI/VM/RunX.lean"), "selector matching")
    expect(group_of("Ideil/UI/RunGit.lean") == "ui-views" and group_of("Ideil/UI/State.lean") == "ui"
           and group_of("Ideil/UI/VM/Hit.lean") == "ui-views" and group_of("lakefile.lean") == "gui",
           "group split")
    tmp = tempfile.mkdtemp(prefix="style-selftest-")
    try:
        for d, files in (("clean", {"Clean.lean": CLEAN, "Page.lean": VERSO}),
                         ("dirty", {"Clean.lean": CLEAN, "Bad.lean": DIRTY["ticket-comment"][0]})):
            for nm, text in files.items():
                os.makedirs(os.path.join(tmp, d), exist_ok=True)
                with open(os.path.join(tmp, d, nm), "w", encoding="utf-8", newline="") as fh:
                    fh.write(text)
        os.makedirs(os.path.join(tmp, "scripts"))
        devnull = open(os.devnull, "w")
        saved, sys.stdout = sys.stdout, devnull
        try:
            rc_clean = main(["--enforce", "clean/"], root=tmp)
            rc_dirty = main(["--enforce", "dirty/"], root=tmp)
            with open(os.path.join(tmp, ENFORCED), "w") as fh:
                fh.write("# enforced\nclean/\n")
            rc_rep_clean = main([], root=tmp)
            with open(os.path.join(tmp, ENFORCED), "a") as fh:
                fh.write("dirty/Bad.lean  # the dirty file\n")
            rc_rep_dirty = main([], root=tmp)
            os.makedirs(os.path.join(tmp, "loose"))
            with open(os.path.join(tmp, ENFORCED), "w") as fh:
                fh.write("clean/\n")
            rc_rep_loose_clean = main([], root=tmp)
            with open(os.path.join(tmp, "loose", "Rm.lean"), "w", encoding="utf-8") as fh:
                fh.write(DIRTY["removal"][0])
            rc_rep_loose = main([], root=tmp)
            rc_enf_loose = main(["--enforce"], root=tmp)
            os.remove(os.path.join(tmp, "loose", "Rm.lean"))
            rc_rep_noshell = main([], root=tmp)
            with open(os.path.join(tmp, "loose", "clean.sh"), "w", encoding="utf-8") as fh:
                fh.write('rm -rf "$w"/link' + "/\n")
            rc_rep_shell = main([], root=tmp)
            os.makedirs(os.path.join(tmp, "tests"))
            os.remove(os.path.join(tmp, "loose", "clean.sh"))
            with open(os.path.join(tmp, "tests", "T.lean"), "w", encoding="utf-8") as fh:
                fh.write(DIRTY["removal-spawn"][0])
            rc_rep_tests = main([], root=tmp)
        finally:
            sys.stdout = saved
            devnull.close()
        expect(rc_clean == 0, f"--enforce on the clean directory: exit {rc_clean}")
        expect(rc_dirty == 1, f"--enforce on the dirty directory: exit {rc_dirty}")
        expect(rc_rep_clean == 0, f"report with clean/ enforced: exit {rc_rep_clean}")
        expect(rc_rep_dirty == 1, f"report with dirty/Bad.lean enforced: exit {rc_rep_dirty}")
        expect(rc_rep_loose_clean == 0, f"report with only clean/ enforced: exit {rc_rep_loose_clean}")
        expect(rc_rep_loose == 1, f"report with a removal in a file not enforced: exit {rc_rep_loose}")
        expect(rc_enf_loose == 1, f"--enforce with a removal in a file not enforced: exit {rc_enf_loose}")
        expect(rc_rep_noshell == 0, f"report after the removal was taken out: exit {rc_rep_noshell}")
        expect(rc_rep_shell == 1, f"report with a shell `rm -r` operand ending in a slash: exit {rc_rep_shell}")
        expect(rc_rep_tests == 1, f"report with a spawn of `rm -rf` under tests/: exit {rc_rep_tests}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    for f in fails:
        print("selftest FAIL: " + f)
    n = len(DIRTY) + 7
    print(f"style-check selftest: {n} fixtures, {len(FIXABLE) + len(UNFIXABLE)} fix cases, "
          f"10 enforce cases; " + ("PASS" if not fails else f"FAIL ({len(fails)})"))
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
