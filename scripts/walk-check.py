#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Walk gate: every recursive walk of IDEiL's folders goes through the one tree walk.

`Ideil.Project.Tree.walkWith` is the one tree walk of the product: it ends on a link cycle, lists
nothing outside its root, never enters a `.git`, and is bounded in files and depth. A walk written
anywhere else has missed those rules before (the Project Stats page's input walk followed links out
of the workspace and never ended on a cycle). So every place in the product's sources that lists a
directory is named here, with what it is and why it may list:

  * Lean (Ideil/, IdeilGui/, the root *Main.lean files): `Rt.IO.listDir` or an unqualified
    `listDir`, `.readDir`, `walkDir`, `removeDirAll`;
  * C and Objective-C (c/): `opendir`, `fdopendir`, `readdir`, `scandir`, `nftw`, `fts_open`.

Each such call sits in a declaration (a Lean `def`, a C function); SITES names it with its kind:
`walker` (the one tree walk), `one-level` and `two-levels` (a fixed number of listings, never
recursive: the check fails when the declaration is `partial`, holds a `let rec` or calls itself),
`destructive` (a removal that must see every link to unlink it), `own-rules` (a walk whose rules
the one walk does not have, with the reason), or `wrapper` (the system call itself). The gate fails
on a listing in a declaration SITES does not name, and on a SITES entry that no longer lists.

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing.

    walk-check.py [--root DIR]    check; exit 0 when every listing is named, 1 otherwise, 2 usage
    walk-check.py --selftest      plant an unnamed walk and a one-level site made recursive; exit 0
                                  iff both are caught and the clean tree passes
"""
import os
import re
import shutil
import sys
import tempfile

# Every directory listing of the product, by "file:declaration": (kind, why it may list).
SITES = {
    "Ideil/Project/Tree.lean:walkWith": (
        "walker", "the one tree walk: link cycles end, nothing outside the root, no .git, bounded"),
    "Ideil/Project/Tree.lean:listEntries": (
        "one-level", "the Explorer's listing of one expanded folder"),
    "Ideil/Rt/IO.lean:listDir": ("wrapper", "the sorted names of one folder (c/ideil_sys.c)"),
    "Ideil/UI/Launch.lean:cleanStale": (
        "one-level", "stale per-process files in $TMPDIR, removed by name"),
    "Ideil/Project/BlueprintAnchors.lean:resolveSource": (
        "two-levels", "a source file in the root's folders, then in each .lake/packages folder"),
    "Ideil/Project/BlueprintCache.lean:findGenerator": (
        "one-level", "the generator among the root's .lean files"),
    "Ideil/Project/BlueprintCache.lean:statsInputs": (
        "one-level", "the README, licence and comparator.json at the root (the walk: walkWith)"),
    "Ideil/Project/Library.lean:sizeOf": (
        "own-rules", "a downloaded book's disk use: by lstat, never follows a link, depth 64, "
        "and counts its .git on purpose"),
    "Ideil/Project/Library.lean:sweepPartials": (
        "one-level", "the Library folder's own partial folders, by their exact name pattern"),
    "Ideil/Project/Recovery.lean:scan": (
        "one-level", "the recovery copies in IDEiL's own recovery folder"),
    "Ideil/Project/Recovery.lean:loadFor": (
        "one-level", "the recovery copies' names in IDEiL's own recovery folder, filtered by root"),
    "Ideil/Project/Ilean.lean:packages": (
        "one-level", "the folders of .lake/packages (a package folder may be a link)"),
    "Ideil/Project/Workspace.lean:texFilesIn": (
        "two-levels", "a LaTeX blueprint's .tex files and one level of folders, links not followed"),
    "Ideil/Project/ConfigDir.lean:sweepTemps": (
        "one-level", "the names beside a settings file, for its writes' temporary files"),
    "Ideil/Project/ElanToolchain.lean:installedIn": (
        "one-level", "the toolchains installed under elan's home"),
    "Ideil/Project/BuildVerify.lean:walk": (
        "own-rules", "the app bundle IDEiL built, by lstat: every link and odd entry is reported "
        "(not skipped) for Verify This Build, bounded by maxFiles and maxWalkDepth"),
    "Ideil/Engine/SrcPath.lean:workspaceFallback": (
        "one-level", "the package folders of .lake/packages"),
    "c/ideil_sys.c:ideil_sys_list_dir": ("wrapper", "opendir/readdir of one folder"),
    "c/ideil_rmtree.c:clear": (
        "destructive", "Rt.IO.removeAll: rm -r relative to open folder descriptors; every link inside "
        "is unlinked, never followed; at most 100 levels"),
}

LEAN_DIRS = ("Ideil", "IdeilGui")
LEAN_LIST = re.compile(
    r"Rt\.IO\.listDir\b|(?<![.\w])listDir\b|\.readDir\b|\bwalkDir\b|\bremoveDirAll\b")
# a constructor named listDir (the job `AppJob.listDir`, the command `Cmd.listDir`) is no listing
LEAN_CTOR = re.compile(r"^\s*\|\s*listDir\b")
LEAN_DECL = re.compile(
    r"^\s*(?:@\[[^\]]*\]\s*)?((?:private |protected |partial |unsafe |noncomputable )*)"
    r"(?:def|abbrev|theorem|instance|opaque)\s+([^\s(:{\[]+)")
C_LIST = re.compile(r"\b(?:opendir|fdopendir|readdir|scandir|nftw|fts_open)\s*\(")
C_FUNC = re.compile(r"^[A-Za-z_][\w \t\*]*?\b(\w+)\s*\([^;]*$")


def strip_lean(text):
    """The Lean source with comments and docstrings blanked (newlines kept, so lines still count)."""
    out, i, depth, n = [], 0, 0, len(text)
    while i < n:
        if text.startswith("/-", i):
            depth += 1; i += 2; out.append("  "); continue
        if depth and text.startswith("-/", i):
            depth -= 1; i += 2; out.append("  "); continue
        if not depth and text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i)); i = j; continue
        if not depth and text[i] == '"':  # a string literal is kept as blanks between its quotes
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            out.append('"' + " " * max(0, min(j, n) - i - 1) + '"'); i = j + 1; continue
        c = text[i]
        out.append(c if not depth or c == "\n" else " ")
        i += 1
    return "".join(out)


def lean_decls(lines):
    """(line index, modifiers, short name) of every declaration header, in order."""
    out = []
    for k, line in enumerate(lines):
        m = LEAN_DECL.match(line)
        if m and (len(line) - len(line.lstrip())) <= 2:
            out.append((k, m.group(1), m.group(2).split(".")[-1]))
    return out


def lean_sites(path, rel):
    """{(file:decl): body text} for every Lean declaration of `path` that lists a directory."""
    text = strip_lean(open(path, encoding="utf-8").read())
    lines = text.split("\n")
    decls = lean_decls(lines)
    found = {}
    for k, line in enumerate(lines):
        if not LEAN_LIST.search(line) or LEAN_CTOR.match(line):
            continue
        owner = None
        for d in decls:
            if d[0] <= k:
                owner = d
        if owner is None:
            found[f"{rel}:<top>"] = ("", "", "")
            continue
        end = next((d[0] for d in decls if d[0] > owner[0]), len(lines))
        found[f"{rel}:{owner[2]}"] = (owner[1], owner[2], "\n".join(lines[owner[0]:end]))
    return found


def c_sites(path, rel):
    """{(file:function): ("", name, body)} for every C function of `path` that lists a directory."""
    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
    found = {}
    for k, line in enumerate(lines):
        if not C_LIST.search(line) or line.lstrip().startswith(("/*", "*", "//")):
            continue
        name = "<top>"
        for j in range(k, -1, -1):
            m = C_FUNC.match(lines[j])
            if m and not lines[j].startswith((" ", "\t", "#")):
                name = m.group(1)
                break
        found[f"{rel}:{name}"] = ("", name, "")
    return found


def recursive(mods, name, body):
    """Whether a Lean declaration walks without bound: `partial`, a `let rec`, or a call to itself."""
    if "partial" in mods or re.search(r"\blet rec\b", body):
        return True
    rest = body.split("\n", 1)[1] if "\n" in body else ""
    return re.search(r"(?<![\w.'])" + re.escape(name) + r"(?![\w'])", rest) is not None


def scan(root):
    """Every listing site of the product's sources under `root`."""
    found = {}
    files = [f for f in os.listdir(root) if f.endswith("Main.lean")]
    for d in LEAN_DIRS:
        for base, dirs, names in os.walk(os.path.join(root, d)):
            dirs[:] = [x for x in dirs if x not in (".lake", "__pycache__")]
            files += [os.path.relpath(os.path.join(base, f), root) for f in names if f.endswith(".lean")]
    for rel in sorted(files):
        found.update(lean_sites(os.path.join(root, rel), rel))
    cdir = os.path.join(root, "c")
    if os.path.isdir(cdir):
        for f in sorted(os.listdir(cdir)):
            if f.endswith((".c", ".m")):
                found.update(c_sites(os.path.join(cdir, f), "c/" + f))
    return found


def check(root, sites=SITES):
    """The problems found under `root` (empty when every listing is named and none is stale)."""
    found = scan(root)
    problems = []
    for key, (mods, name, body) in sorted(found.items()):
        if key not in sites:
            problems.append(f"{key}: lists a directory outside Tree.walkWith and is not named in "
                            "scripts/walk-check.py (walk with Tree.walkWith, or name the site with its kind "
                            "and reason)")
            continue
        kind = sites[key][0]
        if kind in ("one-level", "two-levels") and body and recursive(mods, name, body):
            problems.append(f"{key}: named as {kind} but recursive (partial, let rec or a call to itself): "
                            "walk with Tree.walkWith")
    for key in sorted(set(sites) - set(found)):
        problems.append(f"{key}: named in scripts/walk-check.py but lists no directory any more "
                        "(remove the entry)")
    return problems, found


def selftest():
    """Plant an unnamed recursive walk and a one-level site made recursive in a copy; both caught."""
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ok = True
    t = tempfile.mkdtemp(prefix="walk-check.")
    try:
        for d in LEAN_DIRS + ("c",):
            shutil.copytree(os.path.join(here, d), os.path.join(t, d),
                            ignore=shutil.ignore_patterns(".lake", "*.o"))
        p0, _ = check(t)
        if p0:
            print("  selftest: the clean copy failed:", *p0, sep="\n    ")
            ok = False
        planted = os.path.join(t, "Ideil", "Project", "PlantedWalk.lean")
        with open(planted, "w", encoding="utf-8") as f:
            f.write("/-- planted -/\npartial def plantedWalk (d : System.FilePath) : IO Unit := do\n"
                    "  for n in ← Ideil.Rt.IO.listDir d do plantedWalk (d / n)\n")
        p1, _ = check(t)
        if not any("PlantedWalk.lean:plantedWalk" in p for p in p1):
            print("  selftest: a planted recursive walk passed")
            ok = False
        os.remove(planted)
        tree = os.path.join(t, "Ideil", "Project", "Tree.lean")
        src = open(tree, encoding="utf-8").read()
        src = src.replace("def listEntries (dir : System.FilePath)", "partial def listEntries (dir : System.FilePath)")
        open(tree, "w", encoding="utf-8").write(src)
        p2, _ = check(t)
        if not any("Tree.lean:listEntries" in p and "recursive" in p for p in p2):
            print("  selftest: a one-level site made recursive passed")
            ok = False
    finally:
        shutil.rmtree(t, ignore_errors=True)
    print("walk-check: selftest " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    """Parse the arguments, run the check or the self-test, print the verdict."""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if argv == ["--selftest"]:
        return selftest()
    if len(argv) == 2 and argv[0] == "--root":
        root = argv[1]
    elif argv:
        print(__doc__.strip().split("\n\n")[-1], file=sys.stderr)
        return 2
    problems, found = check(root)
    if problems:
        print(*problems, sep="\n")
        print(f"walk-check: FAIL ({len(problems)} problem(s))")
        return 1
    walkers = sum(1 for k in found if SITES[k][0] == "walker")
    print(f"walk-check: PASS ({len(found)} listing sites named; {walkers} tree walk)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
