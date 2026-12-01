#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The manual's ratchet on plain names: counts, per chapter, the spans in backticks of the manual's prose
that could be a checked role instead, and fails when a chapter of the ratchet file has more of a kind than
its committed count.

    python3 -I scripts/docs-ratchet.py              report every chapter, gate the listed ones (exit 1 on a rise)
    python3 -I scripts/docs-ratchet.py --list       also print every countable span with its place
    python3 -I scripts/docs-ratchet.py --update     lower the listed counts to what is measured (never raises)
    python3 -I scripts/docs-ratchet.py --add FILE   list a chapter at its measured counts (a migrated chapter)
    python3 -I scripts/docs-ratchet.py --selftest

A span counts when it is plain (not the argument of a role such as {name}, {api} or {file}, not in a fenced
block or a %%% block) and its text is, in this order:
  env     an IDEIL_* variable of the registry (docs/FEATURES.md, "Settings and environment", kind env): {env};
  file    a path git tracks (a file, or a directory written with a trailing /): {file};
  cfun    a C or Objective-C function of the purity ledger (docs/PURITY.md) whose name has a `_` (the
          ledger also lists file-local helpers such as `where` or `find`, which are mostly English): {cfun};
  module  a module with an API page (`{apiModule M}` in manual/Manual/Api/): {api};
  name    a constant IDEiL defines (`Ideil…`, `IdeilGui…`, from the build's .ilean files), written in full or as a
          dotted suffix of exactly one such name (`Serve.stop`): {name}. A single word is never counted
          (`update`, `State`).
The chapters are the hand-written pages of the manual (files with `#doc` under manual/Manual/, without the
API reference, the generated Non-Lean chapter and files marked GENERATED).

The ratchet file, manual/ratchet.tsv, lists the chapters whose counts are gated: a count may fall, never rise.
Only the packages that migrate chapters to roles add rows or lower counts (--add, --update); every other
chapter is reported and not gated, so a change elsewhere in the manual never fails here.
Python, not Lean: a gate over the manual's sources, git and two Markdown tables, run by scripts/docs-coverage.sh
without a build (the repository's tooling is Python and shell).
"""
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = ["env", "file", "cfun", "module", "name"]
RATCHET = os.path.join("manual", "ratchet.tsv")
HEADER = """# The manual's ratchet on plain names (scripts/docs-ratchet.py): per chapter, the number of plain spans
# in backticks that could be a checked role, by kind. A count may fall, never rise; lower it with
# `python3 -I scripts/docs-ratchet.py --update`, list a migrated chapter with `--add <file>`.
# chapter\tenv\tfile\tcfun\tmodule\tname
"""


def read(path):
    """The text of a file under the root (UTF-8)."""
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def table_cells(line):
    """The trimmed cells of a Markdown table row, or None for another line."""
    t = line.strip()
    if len(t) >= 2 and t.startswith("|") and t.endswith("|"):
        return [c.strip() for c in t[1:-1].split("|")]
    return None


def unquote(cell):
    """A cell without the backticks around it."""
    return cell[1:-1] if len(cell) >= 2 and cell.startswith("`") and cell.endswith("`") else cell


def env_registry(features):
    """The IDEIL_* variables of the registry: rows of kind env in "Settings and environment"."""
    out, inside = set(), False
    for line in features.split("\n"):
        if line.startswith("## ") or line.startswith("# "):
            inside = line == "## Settings and environment"
            continue
        cells = table_cells(line) if inside else None
        if cells and len(cells) > 1 and cells[1] == "env":
            out.add(unquote(cells[0]))
    return out


def ledger_functions(purity):
    """The functions of the ledger's C and Objective-C rows (docs/PURITY.md, the last cell)."""
    out, inside = set(), False
    for line in purity.split("\n"):
        if line.startswith("<!-- ledger:begin"):
            inside = True
        elif line.startswith("<!-- ledger:end"):
            inside = False
        elif inside:
            cells = table_cells(line)
            if cells and unquote(cells[0]).endswith((".c", ".m", ".h")):
                out.update(f.strip() for f in cells[-1].split(",") if f.strip())
    return out


def tracked_paths():
    """The files git tracks, and every directory above one (written with a trailing /)."""
    files = subprocess.run(["git", "-C", ROOT, "ls-files"], check=True, capture_output=True,
                           text=True).stdout.split("\n")
    out = set()
    for f in files:
        if not f:
            continue
        out.add(f)
        parts = f.split("/")
        for i in range(1, len(parts)):
            out.add("/".join(parts[:i]) + "/")
    return out


def api_modules():
    """The modules with a page in the API reference (`{apiModule M}` in manual/Manual/Api/)."""
    mods = set()
    api = os.path.join(ROOT, "manual", "Manual", "Api")
    for dp, _, fs in os.walk(api):
        for f in fs:
            if f.endswith(".lean"):
                mods.update(re.findall(r"\{apiModule ([^\s}]+)", read(os.path.relpath(os.path.join(dp, f), ROOT))))
    return mods


def declarations():
    """The constants IDEiL's modules define, from the .ilean files of the build (a module counts only while
    its source file exists, so a renamed module's old output is ignored); private names left out."""
    out = set()
    lib = os.path.join(ROOT, ".lake", "build", "lib", "lean")
    for dp, _, fs in os.walk(lib):
        for f in fs:
            if not f.endswith(".ilean"):
                continue
            rel = os.path.relpath(os.path.join(dp, f), lib)[: -len(".ilean")]
            if rel.split(os.sep)[0] not in ("Ideil", "IdeilGui") or not os.path.exists(
                    os.path.join(ROOT, rel + ".lean")):
                continue
            with open(os.path.join(dp, f), encoding="utf-8") as h:
                refs = json.load(h).get("references", {})
            mod = rel.replace(os.sep, ".")
            for key, v in refs.items():
                c = json.loads(key).get("c")
                if c and c.get("m") == mod and v.get("definition") and "_private" not in c["n"]:
                    out.add(c["n"])
    if not out:
        raise SystemExit("docs-ratchet: no .ilean files under .lake/build/lib/lean: build IDEiL first")
    return out


def suffix_index(decls):
    """Every dotted suffix of two or more components of a declaration name, with the names it ends."""
    out = {}
    for d in decls:
        parts = d.split(".")
        for i in range(1, len(parts) - 1):
            out.setdefault(".".join(parts[i:]), set()).add(d)
    return out


class Registries:
    """What a span is checked against: the variables, the tracked paths, the ledger, the API index."""

    def __init__(self, env, paths, cfuns, mods, decls):
        """Keeps the five sets and builds the suffix index of the declarations."""
        self.env, self.paths, self.cfuns, self.mods, self.decls = env, paths, cfuns, mods, decls
        self.suffixes = suffix_index(decls)

    @staticmethod
    def load():
        """The registries of the repository."""
        return Registries(env_registry(read("docs/FEATURES.md")), tracked_paths(),
                          ledger_functions(read("docs/PURITY.md")), api_modules(), declarations())

    def kind(self, text):
        """The role a span's text could be (a KINDS entry), or None."""
        if re.fullmatch(r"IDEIL_[A-Z0-9_]+", text):
            return "env" if text in self.env else None
        if text in self.paths:
            return "file"
        if text in self.cfuns and "_" in text:
            return "cfun"
        if text in self.mods:
            return "module"
        if re.fullmatch(r"[A-Za-z_][\w'!?]*(\.[A-Za-z_][\w'!?]*)+", text):
            if text in self.decls or len(self.suffixes.get(text, ())) == 1:
                return "name"
        return None


SPAN = re.compile(r"(`+)(.+?)\1")


def prose_spans(text):
    """The plain spans in backticks of a Verso chapter's prose: (line number, text) for each span after
    the `#doc` line that is outside fenced blocks and %%% blocks and not a role's argument."""
    out, started, fence, meta = [], False, None, False
    for n, line in enumerate(text.split("\n"), 1):
        if not started:
            started = line.startswith("#doc ")
            continue
        s = line.strip()
        if fence:
            if s.startswith(fence) and s.strip("`") == "":
                fence = None
            continue
        m = re.match(r"(`{3,})", s)
        if m:
            fence = m.group(1)
            continue
        if s == "%%%":
            meta = not meta
            continue
        if meta:
            continue
        for sm in SPAN.finditer(line):
            if sm.start() > 0 and line[sm.start() - 1] == "}":
                continue
            out.append((n, sm.group(2).strip()))
    return out


def chapters():
    """The hand-written chapters: files with `#doc` under manual/Manual, without the API reference,
    the generated Non-Lean chapter and files marked GENERATED; paths relative to the root."""
    out = []
    base = os.path.join(ROOT, "manual", "Manual")
    for dp, _, fs in os.walk(base):
        for f in sorted(fs):
            rel = os.path.relpath(os.path.join(dp, f), ROOT)
            if not f.endswith(".lean") or rel.startswith(os.path.join("manual", "Manual", "Api") + os.sep):
                continue
            text = read(rel)
            if "\n#doc " not in text or "GENERATED" in text or rel.endswith("NonLean.lean"):
                continue
            out.append(rel)
    return sorted(out)


def count(text, reg):
    """The countable spans of a chapter's text: {kind: [(line, span)]}."""
    out = {k: [] for k in KINDS}
    for n, span in prose_spans(text):
        k = reg.kind(span)
        if k:
            out[k].append((n, span))
    return out


def load_ratchet(path):
    """The ratchet file: {chapter: {kind: count}} (an absent file is empty)."""
    out = {}
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for i, line in enumerate(f, 1):
            if line.startswith("#") or not line.strip():
                continue
            cells = line.rstrip("\n").split("\t")
            if len(cells) != 1 + len(KINDS) or not all(c.isdigit() for c in cells[1:]):
                raise SystemExit(f"docs-ratchet: {path}:{i}: expected <chapter> and {len(KINDS)} counts")
            out[cells[0]] = dict(zip(KINDS, map(int, cells[1:])))
    return out


def save_ratchet(path, rows):
    """Writes the ratchet file, chapters sorted."""
    with open(path, "w", encoding="utf-8") as f:
        f.write(HEADER)
        for ch in sorted(rows):
            f.write("\t".join([ch] + [str(rows[ch][k]) for k in KINDS]) + "\n")


def run(reg, texts, ratchet, listing=False, out=print):
    """The report and the gate over chapter texts ({chapter: text}) against ratchet rows: returns the
    measured counts and the rises ([(chapter, kind, committed, measured, spans)])."""
    measured, rises = {}, []
    totals = {k: 0 for k in KINDS}
    for ch in sorted(texts):
        c = count(texts[ch], reg)
        measured[ch] = {k: len(c[k]) for k in KINDS}
        for k in KINDS:
            totals[k] += measured[ch][k]
        if ch in ratchet:
            for k in KINDS:
                if measured[ch][k] > ratchet[ch][k]:
                    rises.append((ch, k, ratchet[ch][k], measured[ch][k], c[k]))
        if listing:
            for k in KINDS:
                for n, span in c[k]:
                    out(f"{ch}:{n}: `{span}` could be {{{'api' if k == 'module' else k}}}")
    listed = [ch for ch in measured if ch in ratchet]
    gated = sum(sum(measured[ch].values()) for ch in listed)
    out("plain spans that could be roles: " + ", ".join(f"{k} {totals[k]}" for k in KINDS) +
        f" ({sum(totals.values())} in {len(measured)} chapters; {gated} in the {len(listed)} gated)")
    for ch in sorted(ratchet):
        if ch not in measured:
            out(f"note: {ch} is in {RATCHET} but is not a chapter any more (remove its row)")
        elif any(measured[ch][k] < ratchet[ch][k] for k in KINDS):
            out(f"note: {ch} has fewer than its committed counts: lower them with --update")
    return measured, rises


def selftest():
    """The gate on planted chapters: counts each kind, skips roles, fences and %%% blocks, gates only the
    listed chapters, fails on a rise and passes a fall; --update never raises."""
    reg = Registries({"IDEIL_HOME"}, {"c/a.c", "c/", "docs/x.md"}, {"ideil_a", "where"}, {"Ideil.A"},
                     {"Ideil.A.Thing.go", "Ideil.A.top"})
    chapter = ("/- header with `c/a.c` -/\n#doc (Manual) \"T\" =>\n%%%\ntag := \"`c/a.c`\"\n%%%\n"
               "`IDEIL_HOME`, `IDEIL_NOPE`, `c/a.c`, `c/`, `docs/x.md`, `ideil_a`, `Ideil.A`,\n"
               "`Thing.go`, `go`, `where`, `Ideil.A.top`, ``A.top``, {env}`IDEIL_HOME`, {name}`Thing.go`.\n"
               "```\n`c/a.c` in a fence\n```\n")
    ok = True

    def check(what, cond):
        """Prints one result and keeps the overall verdict."""
        nonlocal ok
        print(("  ok   " if cond else "  FAIL ") + what)
        ok = ok and cond

    sink = []
    c = count(chapter, reg)
    check("each kind counted once per plain span (env 1, file 3, cfun 1, module 1, name 3)",
          {k: len(c[k]) for k in KINDS} == {"env": 1, "file": 3, "cfun": 1, "module": 1, "name": 3})
    check("a role's argument, a fence, the header and a %%% block are not counted",
          all(n == 6 or n == 7 for k in KINDS for n, _ in c[k]))
    _, rises = run(reg, {"a.lean": chapter, "b.lean": chapter}, {}, out=sink.append)
    check("an unlisted chapter is reported, not gated", rises == [])
    _, rises = run(reg, {"a.lean": chapter}, {"a.lean": {"env": 1, "file": 2, "cfun": 1, "module": 1,
                                                         "name": 3}}, out=sink.append)
    check("a rise in a listed chapter fails, naming the kind", [(r[0], r[1]) for r in rises] == [("a.lean", "file")])
    _, rises = run(reg, {"a.lean": chapter}, {"a.lean": {"env": 1, "file": 9, "cfun": 1, "module": 1,
                                                         "name": 3}}, out=sink.append)
    check("a fall passes, with a note to lower the count", rises == [] and any("--update" in s for s in sink))
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "r.tsv")
        save_ratchet(p, {"a.lean": {"env": 0, "file": 9, "cfun": 0, "module": 0, "name": 0}})
        rows = load_ratchet(p)
        lowered = update_rows(rows, {"a.lean": {"env": 1, "file": 3, "cfun": 1, "module": 1, "name": 3}})
        check("--update lowers a count and never raises one",
              lowered["a.lean"] == {"env": 0, "file": 3, "cfun": 0, "module": 0, "name": 0})
    print("docs-ratchet selftest: " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def update_rows(rows, measured):
    """The ratchet rows with each count lowered to the measured one where that is smaller."""
    return {ch: {k: min(v[k], measured.get(ch, v)[k]) for k in KINDS} for ch, v in rows.items()}


def main(argv):
    """Runs the report and gate, or --update, --add FILE, --list, --selftest."""
    if "--selftest" in argv:
        return selftest()
    reg = Registries.load()
    texts = {ch: read(ch) for ch in chapters()}
    path = os.path.join(ROOT, RATCHET)
    ratchet = load_ratchet(path)
    measured, rises = run(reg, texts, ratchet, listing="--list" in argv)
    if "--add" in argv:
        i = argv.index("--add")
        ch = os.path.normpath(argv[i + 1]) if i + 1 < len(argv) else ""
        if ch not in measured:
            print(f"docs-ratchet: {ch or '(none)'} is not a chapter of the manual")
            return 2
        ratchet[ch] = ratchet.get(ch, measured[ch])
        save_ratchet(path, update_rows(ratchet, measured))
        print(f"docs-ratchet: {ch} listed at " + ", ".join(f"{k} {ratchet[ch][k]}" for k in KINDS))
        return 0
    if "--update" in argv:
        save_ratchet(path, update_rows(ratchet, measured))
        print(f"docs-ratchet: {RATCHET} lowered to the measured counts")
        return 0
    for ch, k, was, now, spans in rises:
        print(f"FAIL {ch}: {now} plain {k} spans, the ratchet allows {was}; write them as roles:")
        for n, span in spans:
            print(f"     {ch}:{n}: `{span}`")
    print("docs-ratchet: " + ("FAIL" if rises else "PASS"))
    return 1 if rises else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
