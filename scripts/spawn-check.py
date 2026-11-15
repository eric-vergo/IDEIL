#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Spawn gate: every place the product starts a process is named, with why a folder in restricted
mode cannot make it run the folder's code.

macOS gives Lean no sandbox, so a folder the user did not write is hostile code: in restricted
mode IDEiL must run nothing the folder chooses (Lake, its lakefile, an engine elaborating its files,
git with its configuration, its blueprint generator, its toolchain). Every process start in the
product's sources (Ideil/, IdeilGui/, the root *Main.lean files, c/) sits in a declaration (a Lean
`def`, a C function); SITES names each one with its kind:

  * `primitive`: the binding or wrapper every other site starts through;
  * `own`: one of IDEiL's own programs (or a system tool by full path) on IDEiL's own files, with no
    argument a folder chooses;
  * `user`: the user's own action on what they chose (their shell, a URL, the bin);
  * `gated`: runs a folder's code only behind a trust check; GATES names, for each, the declarations
    that hold the check and a word that must still be in them (`engineGate`, `allowed`,
    `permits`, ...), so removing a check fails the gate.

Lean starts: `Rt.IO.spawn`, `Rt.IO.run`, a bare `spawn {` / `run { cmd`, `Pty.spawn`, `sysSpawn`,
`sysPtySpawn`, `IO.Process.spawn` / `output` / `run`. C starts: `posix_spawn`, `posix_spawnp`,
`fork(`, the `exec` family, `system(`, `popen(`. The gate fails on a start in a declaration SITES
does not name, on a SITES entry that starts nothing any more, and on a gate declaration that no
longer holds its word. The parsers are walk-check.py's (`lean_decls`, `strip_lean`, the C function
finder).

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing.

    spawn-check.py [--root DIR]    check; exit 0 when every start is named, 1 otherwise, 2 usage
    spawn-check.py --selftest      plant an unnamed start and remove a trust check; exit 0 iff both
                                   are caught and the clean tree passes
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

# Every declaration that starts a process, by "file:declaration": (kind, why).
SITES = {
    "Ideil/Rt/IO.lean:sysSpawn": ("primitive", "the binding of posix_spawnp"),
    "Ideil/Rt/IO.lean:spawn": ("primitive", "the wrapper every child starts through"),
    "Ideil/Rt/IO.lean:run": ("primitive", "spawn, drain and a time limit"),
    "Ideil/Rt/Pty.lean:sysPtySpawn": ("primitive", "the binding of the pseudo-terminal's fork"),
    "Ideil/Rt/Pty.lean:spawn": ("primitive", "the terminal panel's child, through sysPtySpawn"),
    "c/ideil_spawn.c:ideil_sys_spawn": ("primitive", "posix_spawnp with the descriptors named"),
    "c/ideil_pty.c:ideil_pty_spawn": ("primitive", "fork and execve on a pseudo-terminal"),
    "Ideil/Rt/IO.lean:startGuard": ("own", "/bin/sleep, the stopped leader of a build's group"),
    "Ideil/Rt/IO.lean:descendants": ("own", "/usr/bin/pgrep over IDEiL's own children"),
    "Ideil/Rt/IO.lean:stopTree": ("own", "/usr/bin/pgrep over IDEiL's own children"),
    "Ideil/Rt/Proc.lean:psSample": ("own", "/bin/ps of a child's memory"),
    "Ideil/Rt/Sysroot.lean:askPrefix": (
        "own", "IDEiL's own lean --print-prefix, its toolchain pinned, in `/`"),
    "Ideil/Engine/External.lean:sampleRss": ("own", "/bin/ps of the servers' memory"),
    "Ideil/Engine/Supervised.lean:defaultHardMb": ("own", "/usr/sbin/sysctl hw.memsize"),
    "Ideil/Engine/RuntimePins.lean:readPins": (
        "own", "shasum of the toolchain's runtime while IDEiL itself compiles; never at run time"),
    "Ideil/Project/CodeSite.lean:startOf?": ("own", "/bin/ps of the generation lock's holder"),
    "Ideil/Project/Viewer.lean:available": ("own", "/bin/launchctl managername"),
    "Ideil/Project/Viewer.lean:launch": ("own", "IDEiL's own viewer, a served site's URL"),
    "Ideil/Project/BuildVerify.lean:verifySignature": (
        "own", "/usr/bin/codesign on IDEiL's own bundle"),
    "Ideil/Project/Library.lean:runGit": (
        "own", "git in a fresh repository of IDEiL's Library, sources from IDEiL's catalogue"),
    "Ideil/Kernel/Verify.lean:runWithTimeout": (
        "own", "IDEiL's checker on an export IDEiL wrote, after a gated engine elaborated it"),
    "Ideil/UI/App/Terminal.lean:spawnTermPty": (
        "user", "the user's shell; a restricted folder's PATH is the app's own (termTrusted)"),
    "Ideil/UI/App/Files.lean:openUrl": ("user", "/usr/bin/open on a URL the scheme policy passed"),
    "Ideil/Project/Tree.lean:trashWith": ("user", "/usr/bin/trash on a path the user deletes"),
    "Ideil/Project/Git.lean:spawn": ("gated", "git with the folder's configuration"),
    "Ideil/Project/Build.lean:startWith": ("gated", "the project's lake"),
    "Ideil/Project/Build.lean:spawnResident": ("gated", "the project's lake, a resident build"),
    "Ideil/Project/Setup.lean:runWithTimeout": ("gated", "the project's lake setup-file and lake env"),
    "Ideil/Engine/External.lean:spawn": ("gated", "lean --server on the folder's files"),
    "Ideil/Engine/Supervised.lean:spawn": ("gated", "the worker that elaborates the folder's files"),
    "Ideil/Project/AutoBlueprint.lean:runWorker": ("gated", "the worker that reads the build"),
    "Ideil/Project/AutoBlueprint.lean:viaScript": ("gated", "the project's lean --run"),
    "Ideil/Project/CodeSite.lean:runGenerator": ("gated", "the site generator in the project"),
}

# For each `gated` site: the (file:declaration, word) pairs whose declaration must still hold the
# word, the trust check on the path from the user's action to the start.
GATES = {
    "Ideil/Project/Git.lean:spawn": [
        ("Ideil/UI/App/Jobs.lean:runJob", "forGit"), ("Ideil/UI/App/Jobs.lean:runJob", "allowed")],
    "Ideil/Project/Build.lean:startWith": [
        ("Ideil/UI/EngineBridge/Build.lean:onBuild", "allowed"),
        ("Ideil/UI/EngineBridge/Build.lean:onBlueprint", "allowed"),
        ("Ideil/Project/CodeSite.lean:buildChallenge", "permits")],
    "Ideil/Project/Build.lean:spawnResident": [
        ("Ideil/UI/EngineBridge/Build.lean:onBlueprint", "allowed")],
    "Ideil/Project/Setup.lean:runWithTimeout": [
        ("Ideil/UI/EngineBridge/Config.lean:createEngine", "engineGate"),
        ("Ideil/Project/AutoBlueprint.lean:run", "permits")],
    "Ideil/Engine/External.lean:spawn": [
        ("Ideil/Engine/External.lean:spawn", "gate"),
        ("Ideil/UI/EngineBridge/Config.lean:createEngine", "engineGate")],
    "Ideil/Engine/Supervised.lean:spawn": [
        ("Ideil/Engine/Supervised.lean:spawn", "gate"),
        ("Ideil/UI/EngineBridge/Config.lean:createEngine", "engineGate")],
    "Ideil/Project/AutoBlueprint.lean:runWorker": [
        ("Ideil/Project/AutoBlueprint.lean:run", "permits")],
    "Ideil/Project/AutoBlueprint.lean:viaScript": [
        ("Ideil/Project/AutoBlueprint.lean:run", "permits")],
    "Ideil/Project/CodeSite.lean:runGenerator": [
        ("Ideil/Project/CodeSite.lean:generate", "permits"),
        ("Ideil/UI/App/Jobs.lean:runJob", "allowed")],
}

KINDS = ("primitive", "own", "user", "gated")

LEAN_START = re.compile(
    r"\bRt\.IO\.spawn\b|(?<![.\w])spawn\s*\{|\bRt\.IO\.run\b|(?<![.\w])run\s*\{\s*cmd"
    r"|\bIO\.Process\.(?:spawn|output|run)\b|\bPty\.spawn\b|\bsysSpawn\b|\bsysPtySpawn\b")
C_START = re.compile(
    r"(?<![\w.>])(?:posix_spawnp?|fork|execv|execve|execvp|execl|execlp|execle|system|popen)\s*\(")


def lean_files(root):
    """The product's Lean files under `root`: the Lean dirs and the root mains, relative."""
    files = [f for f in os.listdir(root) if f.endswith("Main.lean")]
    for d in walk.LEAN_DIRS:
        for base, dirs, names in os.walk(os.path.join(root, d)):
            dirs[:] = [x for x in dirs if x not in (".lake", "__pycache__")]
            files += [os.path.relpath(os.path.join(base, f), root) for f in names
                      if f.endswith(".lean")]
    return sorted(files)


def lean_bodies(path, rel):
    """{file:decl: body text} of every declaration of `path`, comments and strings blanked."""
    lines = walk.strip_lean(open(path, encoding="utf-8").read()).split("\n")
    decls = walk.lean_decls(lines)
    out = {}
    for i, (k, _, name) in enumerate(decls):
        stop = decls[i + 1][0] if i + 1 < len(decls) else len(lines)
        key = f"{rel}:{name}"
        out[key] = out.get(key, "") + "\n".join(lines[k:stop])
    return out, lines, decls


def scan(root):
    """Every starting declaration under `root`, and every Lean declaration's body."""
    found, bodies = set(), {}
    for rel in lean_files(root):
        b, lines, decls = lean_bodies(os.path.join(root, rel), rel)
        bodies.update(b)
        for k, line in enumerate(lines):
            if not LEAN_START.search(line):
                continue
            owner = None
            for d in decls:
                if d[0] <= k:
                    owner = d
            found.add(f"{rel}:{owner[2] if owner else '<top>'}")
    cdir = os.path.join(root, "c")
    if os.path.isdir(cdir):
        for f in sorted(os.listdir(cdir)):
            if not f.endswith((".c", ".m")):
                continue
            lines = open(os.path.join(cdir, f), encoding="utf-8", errors="replace").read()
            lines = lines.split("\n")
            for k, line in enumerate(lines):
                code = re.sub(r"/\*.*?\*/", "", line)
                if not C_START.search(code) or line.lstrip().startswith(("/*", "*", "//")):
                    continue
                name = "<top>"
                for j in range(k, -1, -1):
                    m = walk.C_FUNC.match(lines[j])
                    if m and not lines[j].startswith((" ", "\t", "#")):
                        name = m.group(1)
                        break
                found.add(f"c/{f}:{name}")
    return found, bodies


def check(root, sites=SITES, gates=GATES):
    """The problems: unnamed starts, named sites that start nothing, gated sites whose check is
    gone; and what was found."""
    found, bodies = scan(root)
    problems = []
    for key in sorted(found):
        if key not in sites:
            problems.append(f"{key}: starts a process and is not named in scripts/spawn-check.py "
                            "(name it with its kind: primitive, own, user, or gated with the trust "
                            "check on its path in GATES)")
    for key, (kind, _) in sorted(sites.items()):
        if kind not in KINDS:
            problems.append(f"{key}: unknown kind {kind!r}")
        if key not in found:
            problems.append(f"{key}: named in scripts/spawn-check.py but starts no process any "
                            "more (remove the entry)")
        if kind == "gated":
            if not gates.get(key):
                problems.append(f"{key}: gated, but GATES names no trust check for it")
            for decl, word in gates.get(key, []):
                body = bodies.get(decl)
                if body is None:
                    problems.append(f"{key}: its trust check {decl} is gone")
                elif not re.search(r"\b" + re.escape(word) + r"\b", body):
                    problems.append(f"{key}: its trust check {decl} no longer holds `{word}`")
    return problems, found


def selftest():
    """A clean copy passes; a planted unnamed start and a removed trust check are caught."""
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ok = True
    t = tempfile.mkdtemp(prefix="spawn-check.")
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
        planted = os.path.join(t, "Ideil", "Project", "PlantedStart.lean")
        with open(planted, "w", encoding="utf-8") as f:
            f.write("/-- planted -/\ndef plantedLake (root : System.FilePath) : IO Unit := do\n"
                    "  discard <| Ideil.Rt.IO.run { cmd := \"lake\", args := #[\"build\"], "
                    "cwd := root }\n")
        p1, _ = check(t)
        if not any("PlantedStart.lean:plantedLake" in p for p in p1):
            print("  selftest: a planted unnamed start passed")
            ok = False
        os.remove(planted)
        cfg = os.path.join(t, "Ideil", "UI", "EngineBridge", "Config.lean")
        src = open(cfg, encoding="utf-8").read()
        src2 = src.replace("  engineGate path\n  let (eng, info) ← createUngated",
                           "  let (eng, info) ← createUngated", 1)
        src2 = src2.replace("engineGate path; ", "")
        src2 = src2.replace("engineGate p; ", "")
        open(cfg, "w", encoding="utf-8").write(src2)
        p2, _ = check(t)
        if src2 == src or not any("createEngine no longer holds `engineGate`" in p for p in p2):
            print("  selftest: removing the engine's trust check passed")
            ok = False
    finally:
        shutil.rmtree(t, ignore_errors=True)
    print("spawn-check: selftest " + ("PASS" if ok else "FAIL"))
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
        print(f"spawn-check: FAIL ({len(problems)} problem(s))")
        return 1
    n = sum(1 for k in found if SITES.get(k, ("",))[0] == "gated")
    print(f"spawn-check: PASS ({len(found)} start sites named, {n} behind a trust check)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
