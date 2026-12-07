#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Trust gate: every suite that launches IDEiL goes through the suites' workspace trust.

With workspace trust on by default, an app started without a trust file stops at the trust prompt
(a modal dialog) on its first project. The suites are opted in centrally
(docs/design/testing.md):

  * a script or test module that starts `ideil`, `ideil-gui` or the bundled app sources
    `scripts/home-isolate.sh` or imports `home_isolate` (directly, or through the pty harness
    `harness_py`), which export IDEIL_TRUST naming a file that trusts the fixture roots; or it hands
    the launch to such a script (`gui-drive.sh`, ...); or it names IDEIL_TRUST itself;
  * a Lean test main (a `lean_exe` of the lakefile rooted in LeanTests/) calls `disableHomeFiles` or
    `trustFixtureRoots` (LeanTests/Support/Check.lean), unless EXEMPT_MAINS names it with a reason.

It counts the suites (the launching files under tests/ and scripts/, plus the Lean test
mains) and the ones that go through the trust set-up, and fails when the two counts differ, naming
each suite that does not. NOT_LAUNCHERS lists files that name a binary without starting it.

Python, not Lean: a gate over plain source text that must run without a build; it writes nothing.

    trust-suites-check.py [--root DIR]     check; exit 0 when every suite is migrated, 1 otherwise, 2 usage
    trust-suites-check.py --selftest       plant an unmigrated launcher and main; exit 0 iff both are caught
"""
import os
import re
import sys
import tempfile

# A non-comment line that starts the TUI, the GUI or the bundled app (`open -n`; not ideil-engine,
# whose binary consults no trust, nor the test executables, whose mains set their own).
LAUNCH = re.compile(
    r"bin/ideil(?:-gui)?(?![\w.-])|[\"']bin[\"'],\s*[\"']ideil[\"']|MacOS/IDEiL|\bopen -n\b"
    r"|lake exe ideil(?:-gui)?(?![\w-])")
# Going through the suites' trust set-up directly.
DIRECT = re.compile(r"home-isolate\.sh|\bhome_isolate\b|\bharness_py\b|\bIDEIL_TRUST\b")
# Files that name a binary or the bundle without starting it, with the reason.
NOT_LAUNCHERS = {
    "scripts/fresh-binary.sh": "compares a binary with its sources and a fresh build; starts no binary",
    "scripts/proved-pages.py": "reads the release record from a bundle's program file; starts no binary",
    "scripts/api-coverage.sh": "builds the binaries and reads their API",
    "scripts/brand-check.sh": "names the binaries in its allow-list text",
    "scripts/tree-stamp.sh": "hashes the built binaries",
    "scripts/bundle-app.sh": "copies the binaries into the bundle",
    "scripts/crashdump-check.sh": "writes fake crash dumps naming the binary",
    "scripts/watch.sh": "matches the app's process name",
    "scripts/gui-lock.sh": "names the lock and the app's process",
    "scripts/release-data.py": "names the bundle's programs to compare their digests and signatures",
}
# Lean test mains that link none of the workspace's trust checks (no job interpreter, no engine bridge).
EXEMPT_MAINS = {
    "LeanTests.Kernel": "the kernel checker alone",
    "LeanTests.Rt": "the runtime layer alone",
    "LeanTests.Interp": "the interpreter alone",
    "LeanTests.FuzzMain": "pure parsers and the reducer's text paths, no job is run",
    "LeanTests.FeatureDump": "prints the command and menu registry",
    "LeanTests.DocCheck": "reads the built environment's docstrings",
    "LeanTests.Reach": "reads the built environment and the built C objects; starts no IDEiL",
    "LeanTests.NativeView": "the native window and its events alone; no job, no engine, no project",
}
SCAN = ("tests", "scripts")
SKIP_DIRS = {"node_modules", "shots", ".lake", "__pycache__"}
EXTS = (".sh", ".py", ".mjs", ".js")


def code_lines(text):
    """The lines of `text` that are not comments (`#`, `//` or a block comment's `*`)."""
    return [ln for ln in text.splitlines() if not ln.lstrip().startswith(("#", "//", "*"))]


def launchers(root):
    """{relative path: text} of every script under SCAN that starts IDEiL (NOT_LAUNCHERS left out)."""
    out = {}
    for top in SCAN:
        for dp, dn, fn in os.walk(os.path.join(root, top)):
            dn[:] = sorted(d for d in dn if d not in SKIP_DIRS)
            for f in sorted(fn):
                if not f.endswith(EXTS):
                    continue
                p = os.path.join(dp, f)
                rel = os.path.relpath(p, root)
                if rel in NOT_LAUNCHERS or rel == "scripts/trust-suites-check.py":
                    continue
                with open(p, encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
                if any(LAUNCH.search(ln) for ln in code_lines(text)):
                    out[rel] = text
    return out


def through(files, root):
    """The launchers that go through the trust set-up: directly (DIRECT), or by calling a migrated
    script (any file under SCAN that sources or imports the set-up) by its name."""
    helpers = set()
    for top in SCAN:
        for dp, dn, fn in os.walk(os.path.join(root, top)):
            dn[:] = [d for d in dn if d not in SKIP_DIRS]
            for f in fn:
                if f.endswith(EXTS):
                    with open(os.path.join(dp, f), encoding="utf-8", errors="replace") as fh:
                        if DIRECT.search("\n".join(code_lines(fh.read()))):
                            helpers.add(f)
    ok = set()
    for rel, text in files.items():
        code = "\n".join(code_lines(text))
        if DIRECT.search(code) or any(re.search(r"\b" + re.escape(h) + r"\b", code)
                                      for h in helpers if h != os.path.basename(rel)):
            ok.add(rel)
    return ok


def test_mains(root):
    """The lakefile's `lean_exe` roots under LeanTests (module names)."""
    with open(os.path.join(root, "lakefile.lean"), encoding="utf-8") as fh:
        text = fh.read()
    return re.findall(r"root\s*:=\s*`(LeanTests\.[\w.]+)", text)


def main_ok(root, mod):
    """Whether test main `mod` sets the trust up (or is exempt)."""
    if mod in EXEMPT_MAINS:
        return True
    path = os.path.join(root, *mod.split(".")) + ".lean"
    try:
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return False
    return re.search(r"\b(disableHomeFiles|trustFixtureRoots)\b", "\n".join(
        ln for ln in text.splitlines() if not ln.lstrip().startswith("--"))) is not None


def check(root):
    """(suites, migrated, the names of the suites that are not)."""
    files = launchers(root)
    ok = through(files, root)
    mains = test_mains(root)
    good_mains = [m for m in mains if main_ok(root, m)]
    missing = sorted(set(files) - ok) + [m for m in mains if m not in good_mains]
    return len(files) + len(mains), len(ok) + len(good_mains), missing


def selftest():
    """A tree with one migrated and one unmigrated launcher, and one main of each kind: the check
    must count four suites, two migrated, and name the two others."""
    with tempfile.TemporaryDirectory(prefix="trust-suites.") as d:
        for sub in ("scripts", "tests/gui", "LeanTests"):
            os.makedirs(os.path.join(d, sub))
        with open(os.path.join(d, "lakefile.lean"), "w", encoding="utf-8") as fh:
            fh.write("lean_exe a where\n  root := `LeanTests.Good\nlean_exe b where\n  root := `LeanTests.Bad\n")
        files = {
            "scripts/home-isolate.sh": "export IDEIL_TRUST=x\n",
            "tests/gui/good.sh": 'source scripts/home-isolate.sh\n.lake/build/bin/ideil-gui x\n',
            "tests/gui/bad.sh": '# home-isolate.sh only in a comment\n.lake/build/bin/ideil x\n',
            "LeanTests/Good.lean": "def main : IO Unit := do\n  disableHomeFiles\n",
            "LeanTests/Bad.lean": "def main : IO Unit := do\n  -- trustFixtureRoots\n  pure ()\n",
        }
        for rel, text in files.items():
            with open(os.path.join(d, rel), "w", encoding="utf-8") as fh:
                fh.write(text)
        n, m, missing = check(d)
        want = (4, 2, ["tests/gui/bad.sh", "LeanTests.Bad"])
        if (n, m, missing) != want:
            print(f"trust-suites selftest: FAIL (got {(n, m, missing)}, want {want})")
            return 1
    print("trust-suites selftest: PASS")
    return 0


def main(argv):
    """Parse the arguments, run the check or the selftest, print one summary line."""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    args = list(argv)
    if args == ["--selftest"]:
        return selftest()
    if len(args) == 2 and args[0] == "--root":
        root = args[1]
    elif args:
        print(__doc__.strip().splitlines()[-2:][0], file=sys.stderr)
        return 2
    n, m, missing = check(root)
    for name in missing:
        print(f"not through the trust set-up: {name}")
    print(f"trust-suites: {'PASS' if n == m else 'FAIL'} ({m} of {n} suites through the trust set-up)")
    return 0 if n == m else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
