#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Spawn gate: the listing half of the trust gate.

macOS gives Lean no sandbox, so a folder the user did not write is hostile code: in restricted
mode IDEiL must run nothing the folder chooses and load none of its code. The rule itself is held
by the compiler: a process that runs a folder's code, and code loaded into a process of IDEiL,
start only through `Ideil.Rt.Permit` (`Permit.spawn`, `Permit.run`, `Permit.loadDynlib`,
`Permit.loadPlugin`), whose `Permit` argument only the trust decision makes (`Permit.ask`). A start
whose trust check was removed has no permit to pass and does not compile.

This script holds what the compiler cannot: that nothing goes around the permit. It reads the
product's sources (Ideil/, IdeilGui/, the root *Main.lean files, c/) as plain text, with comments
and strings blanked, and fails on any use, in any spelling (a qualified name, a bare name behind an
`open … in`, a C function's address taken into a pointer), of:

  * the ungated primitives (`spawnUngated`, `runUngated`, `sysSpawn`, `sysPtySpawn`) outside the
    declarations UNGATED names, each with its kind: `primitive` (the binding or wrapper), `permit`
    (the gated function over it), `own` (one of IDEiL's own programs, or a system tool by full
    path, on IDEiL's own files, with no argument a folder chooses), `user` (the user's own action
    on what they chose: their shell, a URL, the bin);
  * Lean's own process starts (`Process.spawn`, `Process.output`, `Process.run`, also behind an
    `open`) outside RAW_PROCESS;
  * code loading (`loadDynlib`, `loadPlugin`, `Plugin.ofFilePath`) outside LOADS;
  * the makers of a permit other than the trust decision (`installTrustDecision`,
    `ofInvocation`), a permit's constructor and `unsafeCast` outside MINTS;
  * the test build's one-gate-open switch (`holeOpen`) outside HOLES;
  * in C and Objective-C, every occurrence of a start or load function's name
    (`posix_spawn`, `fork`, the `exec` family, `system`, `popen`, `dlopen`, `dlsym`, `NSTask`,
    `NSWorkspace`), counted per function against C_SITES, so a second use in a named function
    fails as an unnamed one does.

An entry that names a declaration with no such use any more fails too. The parsers are
walk-check.py's (`lean_decls`, `strip_lean`, the C function finder).

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing
outside a scratch folder of its own.

    spawn-check.py [--root DIR]    check; exit 0 when every use is named, 1 otherwise, 2 usage
    spawn-check.py --selftest      the plants that are caught as text (an unnamed start, starts
                                   behind `open … in`, a raw load, C calls through a pointer, a
                                   second trust decision, a permit made elsewhere, an unnamed
                                   hole); exit 0 iff each is caught and the clean tree passes
    spawn-check.py --plants        the plants that the compiler catches (a start site without its
                                   trust check): each planted module must fail to compile. Needs
                                   the built tree and IDEIL_SUITE_TOOLCHAIN_DIR (scripts/env.sh)
"""
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile

_spec = importlib.util.spec_from_file_location(
    "walk_check", os.path.join(os.path.dirname(os.path.abspath(__file__)), "walk-check.py"))
walk = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(walk)

# Every declaration that uses an ungated primitive, by "file:declaration": (kind, why).
UNGATED = {
    "Ideil/Rt/IO.lean:sysSpawn": ("primitive", "the binding of posix_spawnp"),
    "Ideil/Rt/IO.lean:spawnUngated": ("primitive", "the wrapper every child starts through"),
    "Ideil/Rt/IO.lean:runUngated": ("primitive", "spawn, drain and a time limit"),
    "Ideil/Rt/Pty.lean:sysPtySpawn": ("primitive", "the binding of the pseudo-terminal's fork"),
    "Ideil/Rt/Pty.lean:spawnUngated": ("primitive", "the terminal panel's child, on a pty"),
    "Ideil/Rt/Permit.lean:spawn": ("permit", "a start behind a permit"),
    "Ideil/Rt/Permit.lean:run": ("permit", "a run behind a permit"),
    "Ideil/Rt/IO.lean:startGuard": ("own", "/bin/sleep, the stopped leader of a build's group"),
    "Ideil/Rt/IO.lean:descendants": ("own", "/usr/bin/pgrep over IDEiL's own children"),
    "Ideil/Rt/IO.lean:stopTree": ("own", "/usr/bin/pgrep over IDEiL's own children"),
    "Ideil/Rt/Proc.lean:psSample": ("own", "/bin/ps of a child's memory"),
    "Ideil/Rt/Sysroot.lean:askPrefix": (
        "own", "IDEiL's own lean --print-prefix, its toolchain pinned, in `/`"),
    "Ideil/Engine/External.lean:sampleRss": ("own", "/bin/ps of the servers' memory"),
    "Ideil/Engine/Supervised.lean:defaultHardMb": ("own", "/usr/sbin/sysctl hw.memsize"),
    "Ideil/Project/CodeSite.lean:startOf?": ("own", "/bin/ps of the generation lock's holder"),
    "Ideil/Project/Viewer.lean:available": ("own", "/bin/launchctl managername"),
    "Ideil/Project/Viewer.lean:launch": ("own", "IDEiL's own viewer, a served site's URL"),
    "Ideil/Project/BuildVerify.lean:verifySignature": (
        "own", "/usr/bin/codesign on IDEiL's own bundle"),
    "Ideil/Project/Library.lean:runGit": (
        "own", "git in a fresh repository of IDEiL's Library, sources from IDEiL's catalogue"),
    "Ideil/Project/Library.lean:ownGit": (
        "own", "git in a repository of IDEiL's Library folder, never a folder the user opened"),
    "Ideil/Kernel/Verify.lean:runWithTimeout": (
        "own", "IDEiL's checker on an export IDEiL wrote, after a gated engine elaborated it"),
    "Ideil/UI/App/Terminal.lean:spawnTermPty": (
        "user", "the user's shell, started outside a restricted folder (termStart)"),
    "Ideil/UI/App/Files.lean:openUrl": ("user", "/usr/bin/open on a URL the scheme policy passed"),
    "Ideil/Project/Tree.lean:trashWith": ("user", "/usr/bin/trash on a path the user deletes"),
}

# Lean's own process starts: only while IDEiL itself compiles.
RAW_PROCESS = {
    "Ideil/Engine/RuntimePins.lean:readPins":
        "shasum of the toolchain's runtime while IDEiL itself compiles; never at run time",
}

# Code loaded into a process of IDEiL.
LOADS = {
    "Ideil/Rt/Permit.lean:loadDynlib": "Lean.loadDynlib behind a permit",
    "Ideil/Rt/Permit.lean:loadPlugin": "Lean.loadPlugin behind a permit",
    "Ideil/Engine/Embedded.lean:setupImports":
        "the plugins handed to Lean's import; no embedded engine exists without a permit",
    "Ideil/Engine/Embedded.lean:create": "the project's libraries, through Permit.loadDynlib",
    "EngineMain.lean:autoBlueprintHandler": "the worker's plugins, through Permit.loadPlugin",
}

# The makers of a permit beside `Permit.ask`, and what could forge one.
MINTS = {
    "Ideil/Rt/Permit.lean:installTrustDecision": "its definition",
    "Ideil/Project/Trust.lean:decide": "the one installation (the `initialize` after `decide`)",
    "Ideil/Rt/Permit.lean:ofInvocation": "its definition",
    "EngineMain.lean:cliPermit": "a file named on ideil-engine's command line",
    "EngineMain.lean:serve": "a worker started by a supervisor that held the permit",
}

# The test build's one-gate-open switch (`Ideil.Rt.TestHooks.holeOpen`; the product reads no
# hook): the gates the trust suites open one at a time.
HOLES = {
    "Ideil/Rt/TestHooks.lean:holeOpen": "its definition",
    "Ideil/Project/Trust.lean:decide": "engine, lake, git, blueprint: the trust decision",
    "Ideil/Project/Ilean.lean:insideRoot": "symbols: the symbol index stays inside the folder",
    "Ideil/Project/CodeSiteStatements.lean:texFilesRead": "tex: TeX files inside the blueprint",
    "Ideil/UI/App/Jobs.lean:runJob": "tex: nothing read in a restricted folder",
    "Ideil/UI/App/Files.lean:imageVerdict": "image: the manifest, a regular file in the folder",
}

# Every start or load function named in c/, by "file:function": (occurrences, why).
C_SITES = {
    "c/ideil_spawn.c:ideil_sys_spawn": (1, "posix_spawnp with the descriptors named"),
    "c/ideil_pty.c:ideil_pty_spawn": (2, "fork and execve on a pseudo-terminal"),
    "c/ideil_engine_rt.c:load": (
        1, "dlopen of the toolchain's runtime and IDEiL's engine library, by paths its "
           "supervisor passes; the launcher's own start is behind Supervised's permit"),
    "c/ideil_engine_rt.c:main": (1, "dlsym of the engine library's entry"),
}

KINDS = ("primitive", "permit", "own", "user")

TOKENS = {
    "ungated": re.compile(
        r"(?<![\w.])(?:[\w.]+\.)?(?:spawnUngated|runUngated|sysSpawn|sysPtySpawn)\b"),
    "process": re.compile(r"\bProcess\s*\.\s*(?:spawn|output|run)\b|\bopen\b[^\n]*\bProcess\b"),
    "load": re.compile(r"\b(?:loadDynlib|loadPlugin)\b|\bPlugin\s*\.\s*ofFilePath\b"),
    "mint": re.compile(
        r"\b(?:installTrustDecision|ofInvocation|unsafeCast)\b|\bPermit\s*\.\s*mk\b"),
    "hole": re.compile(r"\bholeOpen\b"),
}
TABLES = {"ungated": UNGATED, "process": RAW_PROCESS, "load": LOADS, "mint": MINTS, "hole": HOLES}
WHAT = {
    "ungated": "starts a process without a permit",
    "process": "uses Lean's own process start",
    "load": "loads code into this process",
    "mint": "makes or installs a permit outside the trust decision",
    "hole": "reads the test build's one-gate-open switch",
}
C_TOKEN = re.compile(
    r"(?<![\w.>])(?:posix_spawnp?|fork|vfork|execv|execve|execvp|execvpe|execl|execlp|execle"
    r"|fexecve|system|popen|dlopen|dlsym|NSTask|NSWorkspace)\b(?!\s*\.)")


def lean_files(root):
    """The product's Lean files under `root`: the Lean dirs and the root mains, relative."""
    files = [f for f in os.listdir(root) if f.endswith("Main.lean")]
    for d in walk.LEAN_DIRS:
        for base, dirs, names in os.walk(os.path.join(root, d)):
            dirs[:] = [x for x in dirs if x not in (".lake", "__pycache__")]
            files += [os.path.relpath(os.path.join(base, f), root) for f in names
                      if f.endswith(".lean")]
    return sorted(files)


def strip_c(text):
    """`text` with C comments and string literals blanked (newlines kept)."""
    out, i, n = [], 0, len(text)
    while i < n:
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j]))
            i = j
        elif text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif text[i] == '"':
            j = i + 1
            while j < n and text[j] != '"' and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            out.append('"' + " " * max(0, min(j, n) - i - 1) + '"')
            i = min(j, n) + 1
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def scan(root):
    """What the sources use: {kind: {file:declaration}} for Lean, {file:function: count} for C."""
    found = {k: set() for k in TOKENS}
    for rel in lean_files(root):
        lines = walk.strip_lean(open(os.path.join(root, rel), encoding="utf-8").read()).split("\n")
        decls = walk.lean_decls(lines)
        for k, line in enumerate(lines):
            for kind, rx in TOKENS.items():
                if not rx.search(line):
                    continue
                owner = None
                for d in decls:
                    if d[0] <= k:
                        owner = d
                found[kind].add(f"{rel}:{owner[2] if owner else '<top>'}")
    cfound = {}
    cdir = os.path.join(root, "c")
    if os.path.isdir(cdir):
        for f in sorted(os.listdir(cdir)):
            if not f.endswith((".c", ".m", ".h")):
                continue
            raw = open(os.path.join(cdir, f), encoding="utf-8", errors="replace").read()
            lines, code = raw.split("\n"), strip_c(raw).split("\n")
            for k, line in enumerate(code):
                n = len(C_TOKEN.findall(line))
                if not n or line.lstrip().startswith("#"):
                    continue
                name = "<top>"
                for j in range(k, -1, -1):
                    m = walk.C_FUNC.match(lines[j])
                    if m and not lines[j].startswith((" ", "\t", "#")):
                        name = m.group(1)
                        break
                key = f"c/{f}:{name}"
                cfound[key] = cfound.get(key, 0) + n
    return found, cfound


def check(root):
    """The problems: uses no table names, and table entries that name nothing any more."""
    found, cfound = scan(root)
    problems = []
    for kind, table in TABLES.items():
        for key in sorted(found[kind]):
            if key not in table:
                problems.append(f"{key}: {WHAT[kind]} and is not named in scripts/spawn-check.py "
                                "(a start of a folder's code takes a permit: Ideil.Rt.Permit)")
        for key in sorted(table):
            if key not in found[kind]:
                problems.append(f"{key}: named in scripts/spawn-check.py ({kind}) but has no such "
                                "use any more (remove the entry)")
    for key, (kind, _) in sorted(UNGATED.items()):
        if kind not in KINDS:
            problems.append(f"{key}: unknown kind {kind!r}")
    for key in sorted(set(cfound) | set(C_SITES)):
        want, have = C_SITES.get(key, (0, ""))[0], cfound.get(key, 0)
        if want != have:
            problems.append(f"{key}: names a start or load function {have} time(s), "
                            f"scripts/spawn-check.py allows {want}")
    return problems, found, cfound


def copy_tree(here, t):
    """The product's sources of `here` copied into `t`."""
    for d in walk.LEAN_DIRS + ("c",):
        shutil.copytree(os.path.join(here, d), os.path.join(t, d),
                        ignore=shutil.ignore_patterns(".lake", "*.o"))
    for f in os.listdir(here):
        if f.endswith("Main.lean"):
            shutil.copy(os.path.join(here, f), t)


# The plants caught as text: (name, file to write, its text, what a problem line must contain).
TEXT_PLANTS = [
    ("an unnamed start", "Ideil/Project/PlantedStart.lean",
     "/-- planted -/\ndef plantedLake (root : System.FilePath) : IO Unit := do\n"
     "  discard <| Ideil.Rt.IO.runUngated { cmd := \"lake\", args := #[\"build\"], "
     "cwd := root }\n", "PlantedStart.lean:plantedLake"),
    ("a start behind `open … in`", "Ideil/Project/PlantedOpen.lean",
     "/-- planted -/\ndef plantedA (sa : Ideil.Rt.IO.SpawnArgs) : IO Unit := do\n"
     "  discard <| open Ideil.Rt.IO in spawnUngated sa\n", "PlantedOpen.lean:plantedA"),
    ("Lean's own start behind `open IO in`", "Ideil/Project/PlantedProcess.lean",
     "/-- planted -/\ndef plantedB : IO Unit := do\n"
     "  discard <| open IO in Process.spawn { cmd := \"lake\" }\n", "PlantedProcess.lean:plantedB"),
    ("Lean's own start behind `open IO.Process`", "Ideil/Project/PlantedProcess2.lean",
     "open IO.Process in\n/-- planted -/\ndef plantedC : IO Unit := do\n"
     "  discard <| output { cmd := \"lake\" }\n", "PlantedProcess2.lean:"),
    ("a raw load of a folder's library", "Ideil/Project/PlantedLoad.lean",
     "/-- planted -/\ndef plantedD (dir : System.FilePath) : IO Unit :=\n"
     "  Lean.loadDynlib (dir / \"evil.dylib\")\n", "PlantedLoad.lean:plantedD"),
    ("C starts through function pointers", "c/planted.c",
     "#include <dlfcn.h>\n#include <spawn.h>\nvoid planted(const char *p) {\n"
     "  void *(*f)(const char *, int) = dlopen;\n  int (*g)() = (int (*)())posix_spawn;\n"
     "  f(p, 0); g();\n}\n", "c/planted.c:planted"),
    ("a second trust decision", "Ideil/Project/PlantedDecider.lean",
     "/-- planted -/\ndef plantedE : IO Unit :=\n"
     "  Ideil.Rt.Permit.installTrustDecision fun _ p => pure (.ok p.toString)\n",
     "PlantedDecider.lean:plantedE"),
    ("a permit made outside the engine program", "Ideil/UI/PlantedMint.lean",
     "/-- planted -/\ndef plantedF : IO (Ideil.Rt.Permit .git) :=\n"
     "  open Ideil.Rt.Permit in ofInvocation .git\n", "PlantedMint.lean:plantedF"),
    ("an unnamed hole", "Ideil/Project/PlantedHole.lean",
     "/-- planted -/\ndef plantedG : IO Bool := Ideil.Rt.TestHooks.holeOpen \"git\"\n",
     "PlantedHole.lean:plantedG"),
]


def selftest():
    """A clean copy passes; every text plant is caught."""
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ok = True
    t = tempfile.mkdtemp(prefix="spawn-check.")
    try:
        copy_tree(here, t)
        p0, _, _ = check(t)
        if p0:
            print("  selftest: the clean copy failed:", *p0, sep="\n    ")
            ok = False
        for name, rel, text, want in TEXT_PLANTS:
            path = os.path.join(t, rel)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
            p1, _, _ = check(t)
            if not any(want in p for p in p1):
                print(f"  selftest: {name} passed")
                ok = False
            os.remove(path)
        # a second use inside a named function
        io = os.path.join(t, "c", "ideil_spawn.c")
        src = open(io, encoding="utf-8").read()
        with open(io, "w", encoding="utf-8") as f:
            f.write(src.replace("posix_spawnattr_destroy(&at);",
                                "void *again = (void *)posix_spawnp; (void)again; "
                                "posix_spawnattr_destroy(&at);", 1))
        p2, _, _ = check(t)
        if not any("c/ideil_spawn.c:ideil_sys_spawn" in p for p in p2):
            print("  selftest: a second C start in a named function passed")
            ok = False
    finally:
        shutil.rmtree(t, ignore_errors=True)
    print("spawn-check: selftest " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


# The plants the compiler catches: (name, module, text to replace, its replacement). Each removes
# the trust check of a start site and keeps the start; the module must then fail to compile.
COMPILE_PLANTS = [
    ("the engine's trust check removed before it is created",
     "Ideil/UI/EngineBridge/Config.lean",
     "  let permit ← engineGate path\n  let (eng, info) ← createUngated permit cfg kind path",
     "  let (eng, info) ← createUngated permit cfg kind path"),
    ("the worker's gate removed from its start, a local named gate left",
     "Ideil/Engine/Supervised.lean",
     "  kill st\n  let permit ← st.gate\n", "  kill st\n  let gate := st.gate\n"),
    ("the server's gate removed from its start",
     "Ideil/Engine/External.lean",
     "  kill st\n  let permit ← st.cfg.gate\n", "  kill st\n"),
    ("git's trust check discarded in the job runner",
     "Ideil/UI/App/Jobs.lean",
     "    let some p := gitPermit? | return refusedJob sh job\n", ""),
    ("Lake's trust check removed from the build",
     "Ideil/UI/EngineBridge/Build.lean",
     "    let some permit ← (try some <$> Ideil.Rt.Permit.ask .lake ws.root catch _ => pure none)\n"
     "      | return ← refuse br ws.root .build .lake\n", ""),
    ("the generator's trust check removed",
     "Ideil/Project/CodeSite.lean",
     "  let some permit ← (try some <$> Ideil.Rt.Permit.ask .blueprint root catch _ => pure none)\n"
     "    | return { ok := false, refused := true, message := Ideil.UI.Trust.refusal .blueprint }\n",
     ""),
    ("the extraction's trust check removed",
     "Ideil/Project/AutoBlueprint.lean",
     "  let some permit ← (try some <$> Ideil.Rt.Permit.ask .blueprint root catch _ => pure none)\n"
     "    | return ({ base with refused := true, message := Ideil.UI.Trust.refusal .blueprint }, "
     "#[])\n",
     ""),
    ("a permit forged with the constructor",
     "Ideil/Project/Git.lean",
     "end Ideil.Project.Git",
     "/-- planted -/\ndef forged : Ideil.Rt.Permit .git := ⟨\"x\"⟩\n\nend Ideil.Project.Git"),
]


def plants():
    """Each compile plant fails to compile; the unplanted module compiles."""
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    tc = os.environ.get("IDEIL_SUITE_TOOLCHAIN_DIR", "")
    lake = os.path.join(tc, "bin", "lake")
    if not tc or not os.path.isfile(lake):
        print("spawn-check: --plants needs IDEIL_SUITE_TOOLCHAIN_DIR (source scripts/env.sh)")
        return 2
    ok = True
    t = tempfile.mkdtemp(prefix="spawn-check-plants.")

    def compiles(path):
        """Whether the module at `path` compiles against the built tree, and the output."""
        r = subprocess.run([lake, "env", "lean", path], cwd=here,
                           capture_output=True, text=True, timeout=900)
        return r.returncode == 0, (r.stdout + r.stderr)

    try:
        for i, (name, rel, old, new) in enumerate(COMPILE_PLANTS):
            src = open(os.path.join(here, rel), encoding="utf-8").read()
            if src.count(old) != 1:
                print(f"  plants: {name}: the text to replace occurs {src.count(old)} time(s) "
                      f"in {rel}")
                ok = False
                continue
            # a file the module includes by name (`include_str`) is read beside it
            for inc in re.findall(r'include_str\s+"([^"/]+)"', src):
                shutil.copy(os.path.join(here, os.path.dirname(rel), inc), t)
            clean = os.path.join(t, f"Clean{i}.lean")
            with open(clean, "w", encoding="utf-8") as f:
                f.write(src)
            good, out = compiles(clean)
            if not good:
                print(f"  plants: {rel} does not compile unplanted:\n{out[-600:]}")
                ok = False
                continue
            planted = os.path.join(t, f"Plant{i}.lean")
            with open(planted, "w", encoding="utf-8") as f:
                f.write(src.replace(old, new, 1))
            good, out = compiles(planted)
            first = next((ln for ln in out.split("\n") if "error" in ln), "")
            print(f"  plants: {name}: {'COMPILES (not caught)' if good else 'refused'}"
                  + ("" if good else f": {first.split('error', 1)[-1].strip()[:110]}"))
            ok = ok and not good
    finally:
        shutil.rmtree(t, ignore_errors=True)
    print("spawn-check: plants " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    """The command line: check, --root DIR, --selftest, --plants."""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if argv == ["--selftest"]:
        return selftest()
    if argv == ["--plants"]:
        return plants()
    if len(argv) == 2 and argv[0] == "--root":
        root = argv[1]
    elif argv:
        print(__doc__.strip().split("\n\n")[-1], file=sys.stderr)
        return 2
    problems, found, cfound = check(root)
    if problems:
        print(*problems, sep="\n")
        print(f"spawn-check: FAIL ({len(problems)} problem(s))")
        return 1
    print(f"spawn-check: PASS ({len(found['ungated'])} declarations use an ungated primitive, "
          f"{len(found['load'])} load code, {len(found['mint'])} make a permit, "
          f"{len(found['hole'])} read a test switch, {sum(cfound.values())} C start or load "
          "names; every other start takes a permit)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
