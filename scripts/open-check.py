#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Open gate: every read of a file by path goes through the bounded readers.

A path the user opens (an argument, the session, a recent file, Quick Open, a link, a workspace
file) may name a FIFO, a device, a link loop or a huge file. A blocking `open(2)` of a FIFO hangs
its caller for ever (an image tab on the main loop hung the window), and an unbounded read of a
huge file exhausts memory. So the product reads files through `Ideil.Rt.IO.readUser` (and
`readBytes`, `readFile` on top of it: links followed, opened without blocking, a regular file only,
a size cap) or `readControl` (the same, never through a link, for small control files). Every
other place in the product's sources that opens a file for reading is named here, with why it
may:

  * Lean (Ideil/, IdeilGui/, the root *Main.lean files): `openRead`, `openNoFollow`, `openUser`,
    `sysOpen`, and the toolchain's `IO.FS.readFile`, `readBinFile`, `lines`, `Handle.mk`,
    `withFile`;
  * C and Objective-C (c/): `open(`, `fopen(`, raylib's `LoadTexture(`, `LoadImage(`,
    `LoadFileData(`, `LoadFont(`, `LoadFontEx(`.

Each such call sits in a declaration (a Lean `def`, a C function); SITES names it with why it may
open. The gate fails on an open in a declaration SITES does not name, and on a SITES entry that no
longer opens. The parsers are walk-check.py's (`lean_decls`, `strip_lean`, the C function finder).

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing.

    open-check.py [--root DIR]    check; exit 0 when every open is named, 1 otherwise, 2 usage
    open-check.py --selftest      plant a blocking open in a new declaration; exit 0 iff it is
                                  caught and the clean tree passes
"""
import importlib.util
import os
import re
import shutil
import sys
import tempfile

_spec = importlib.util.spec_from_file_location(
    "walk_check", os.path.join(os.path.dirname(os.path.abspath(__file__)), "walk-check.py"))
walk = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(walk)

# Every open of a file for reading outside the bounded readers, by "file:declaration": why.
SITES = {
    "Ideil/Rt/IO.lean:sysOpen": "the binding of open(2) itself",
    "Ideil/Rt/IO.lean:openRead": "the wrapper of a blocking read open (only the sites below use it)",
    "Ideil/Rt/IO.lean:openWrite": "a write open (create, truncate or append)",
    "Ideil/Rt/IO.lean:openPrivate": "a write open (mode 0600, never through a link)",
    "Ideil/Rt/IO.lean:openNoFollow": "the wrapper readControl opens with",
    "Ideil/Rt/IO.lean:openUser": "the wrapper readUser opens with",
    "Ideil/Rt/IO.lean:readControl": "the bounded reader of small control files",
    "Ideil/Rt/IO.lean:readUser": "the bounded reader of every file the user opens",
    "Ideil/Rt/IO.lean:writeDurable": "the folder opened to flush its entries to the disk; no read",
    "Ideil/Rt/IO.lean:spawnUngated":
        "/dev/null for a child's standard input; the test build's record of starts (appended)",
    "Ideil/Project/CodeSite.lean:withGenerationLock": "an append open of IDEiL's own lock file",
    "Ideil/Project/AutoBlueprintCore.lean:scriptMain":
        "the request file IDEiL wrote for its worker process, read by that process",
    "IdeilGui/Raylib.lean:backend": "a window shot the same process just wrote (test hook)",
    "IdeilGui/Probe.lean:probe": "the test build's probe of a file it names (test hook)",
    "IdeilGui/Script.lean:fromEnv": "the test build's script file (IDEIL_GUI_SCRIPT, test hook)",
    "EngineMain.lean:<top>": "the worker's command-line test modes read the files they are given",
    "c/ideil_sys.c:ideil_sys_open": "the C side of sysOpen",
    "c/ideil_aeguard.c:<top>": "a write open of a log file",
    "c/ideil_errlog.c:<top>": "a write open of IDEiL's error log, and its folder for a flush",
    "c/ideil_gui_image.c:load_regular": "an image tab's picture: non-blocking, regular, 64 MiB",
    "c/ideil_gui_ui.c:<top>": "the UI and editor font files (the system's, the bundle's)",
    "c/ideil_gui_wheelinj.c:<top>": "the test build's injection file (test hook)",
    "c/ideil_gui_inject.m:<top>": "the test build's injection file (test hook)",
    "c/ideil_gui_win.c:<top>": "two window shots the test hook wrote, compared",
    "c/ideil_pty.c:<top>": "the pseudo-terminal's other end",
    "c/ideil_rmtree.c:<top>": "a folder opened to remove the tree under it (never a link)",
    "c/ideil_rtcheck.c:<top>": "the app bundle's and the shared runtime's own files, hashed",
    "c/ideil_term.c:<top>": "a write open of the terminal's crash text",
}

LEAN_OPEN = re.compile(
    r"\bopenRead\b|\bopenNoFollow\b|\bopenUser\b|\bsysOpen\b"
    r"|IO\.FS\.(?:readFile|readBinFile|lines|Handle\.mk|withFile)\b")
C_OPEN = re.compile(
    r"(?<![\w.>])(?:open|fopen|LoadTexture|LoadImage|LoadFileData|LoadFont|LoadFontEx)\s*\(")


def lean_sites(path, rel):
    """The Lean declarations of `path` (shown as `rel`) that open a file."""
    text = walk.strip_lean(open(path, encoding="utf-8").read())
    lines = text.split("\n")
    decls = walk.lean_decls(lines)
    found = set()
    for k, line in enumerate(lines):
        if not LEAN_OPEN.search(line):
            continue
        owner = None
        for d in decls:
            if d[0] <= k:
                owner = d
        found.add(f"{rel}:{owner[2] if owner else '<top>'}")
    return found


def c_sites(path, rel):
    """The C functions of `path` (shown as `rel`) that open a file."""
    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
    found = set()
    for k, line in enumerate(lines):
        code = re.sub(r"/\*.*?\*/", "", line)
        if not C_OPEN.search(code) or line.lstrip().startswith(("/*", "*", "//")):
            continue
        name = "<top>"
        for j in range(k, -1, -1):
            m = walk.C_FUNC.match(lines[j])
            if m and not lines[j].startswith((" ", "\t", "#")):
                name = m.group(1)
                break
        found.add(f"{rel}:{name}")
    return found


def scan(root):
    """Every opening declaration under `root`: Lean dirs, root mains, c/."""
    found = set()
    files = [f for f in os.listdir(root) if f.endswith("Main.lean")]
    for d in walk.LEAN_DIRS:
        for base, dirs, names in os.walk(os.path.join(root, d)):
            dirs[:] = [x for x in dirs if x not in (".lake", "__pycache__")]
            files += [os.path.relpath(os.path.join(base, f), root) for f in names
                      if f.endswith(".lean")]
    for rel in sorted(files):
        found |= lean_sites(os.path.join(root, rel), rel)
    cdir = os.path.join(root, "c")
    if os.path.isdir(cdir):
        for f in sorted(os.listdir(cdir)):
            if f.endswith((".c", ".m")):
                found |= c_sites(os.path.join(cdir, f), "c/" + f)
    return found


def check(root, sites=SITES):
    """The problems: unnamed opens, and named sites that open nothing; and what was found."""
    found = scan(root)
    # C functions are found by the nearest unindented line that looks like one; a file whose opens
    # sit in a function the finder names differently is named by file
    def named(key):
        return key in sites or f"{key.rsplit(':', 1)[0]}:<top>" in sites
    problems = [f"{key}: opens a file outside Ideil.Rt.IO.readUser / readControl and is not named "
                "in scripts/open-check.py (read with readUser, readBytes or readControl, or name the "
                "site with its reason)" for key in sorted(found) if not named(key)]
    files = {k.rsplit(":", 1)[0] for k in found}
    for key in sorted(sites):
        f = key.rsplit(":", 1)[0]
        if key not in found and not (key.endswith(":<top>") and f in files):
            problems.append(f"{key}: named in scripts/open-check.py but opens no file any more "
                            "(remove the entry)")
    return problems, found


def selftest():
    """A clean copy passes; a planted blocking open and a planted LoadImage are caught."""
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ok = True
    t = tempfile.mkdtemp(prefix="open-check.")
    try:
        for d in walk.LEAN_DIRS + ("c",):
            shutil.copytree(os.path.join(here, d), os.path.join(t, d),
                            ignore=shutil.ignore_patterns(".lake", "*.o"))
        for f in os.listdir(here):
            if f.endswith("Main.lean"):
                shutil.copy(os.path.join(here, f), t)
        p0, _ = check(t)
        if p0:
            print("  selftest: the clean copy failed:", *p0, sep="\n    ")
            ok = False
        planted = os.path.join(t, "Ideil", "UI", "PlantedOpen.lean")
        with open(planted, "w", encoding="utf-8") as f:
            f.write("/-- planted -/\ndef plantedProbe (p : System.FilePath) : IO ByteArray :=\n"
                    "  Ideil.Rt.IO.withFd (Ideil.Rt.IO.Fd.openRead p) (·.readSome 64)\n")
        p1, _ = check(t)
        if not any("PlantedOpen.lean:plantedProbe" in p for p in p1):
            print("  selftest: a planted blocking open passed")
            ok = False
        os.remove(planted)
        cfile = os.path.join(t, "c", "ideil_gui_image.c")
        src = open(cfile, encoding="utf-8").read()
        open(cfile, "w", encoding="utf-8").write(src.replace(
            "Image im = load_regular(path);", "Image im = LoadImage(path);"))
        p2, _ = check(t)
        if not any("ideil_gui_image.c:texture" in p for p in p2):
            print("  selftest: a planted LoadImage of a tab's path passed")
            ok = False
    finally:
        shutil.rmtree(t, ignore_errors=True)
    print("open-check: selftest " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    """The command line: check, --root DIR, --selftest."""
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
        print(f"open-check: FAIL ({len(problems)} problem(s))")
        return 1
    print(f"open-check: PASS ({len(found)} open sites named)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
