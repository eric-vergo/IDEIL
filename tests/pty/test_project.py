# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of Lake project awareness, run once per engine.

    python3 -m unittest tests/pty/test_project.py -v
    IDEIL_TEST_ENGINES=embedded python3 -m unittest tests/pty/test_project.py -v

Each test copies tests/fixtures/lakeproj (without `.lake/`) into a temporary directory. `setUpClass`
builds one copy with `lake build` (exit 1 on purpose: Bad.lean), so A and B have oleans;
`test_unbuilt_*` uses a fresh copy that was never built.

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, ROOT  # noqa: E402

PROJ = os.path.join(ROOT, "tests", "fixtures", "lakeproj")
TEST_TIMEOUT = 90
MARK_COL = 5
COLS, ROWS = 100, 24
MSG_ROW, STATUS_ROW = ROWS - 2, ROWS - 1
ENGINES = [e.strip() for e in os.environ.get("IDEIL_TEST_ENGINES", "embedded,external").split(",")
           if e.strip()]


class _Timeout(Exception):
    pass


def _alarm(_sig, _frame):
    """SIGALRM handler: abort a test that has run longer than TEST_TIMEOUT seconds."""
    raise _Timeout("test exceeded %d s" % TEST_TIMEOUT)


def log(msg):
    """Write `msg` to stderr as an indented bracketed note."""
    sys.stderr.write("    [%s]\n" % msg)


def copy_project(dst):
    """Copy the lakeproj fixture (without `.lake/`) to `dst` and return `dst`."""
    shutil.copytree(PROJ, dst, ignore=shutil.ignore_patterns(".lake"))
    return dst


def lake_build(root):
    """Run `lake build` in `root` (up to 120 s) and return the completed process; a non-zero exit is
    expected.
    """
    lake = os.path.join(os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"], "bin", "lake")  # the pinned toolchain's
    return subprocess.run([lake, "build"], cwd=root, capture_output=True, text=True, timeout=120)


class _Project:
    ENGINE = None

    @classmethod
    def setUpClass(cls):
        """Build one copy of the fixture project with `lake build` and check that A.olean exists."""
        cls.base = tempfile.mkdtemp(prefix="ideil-proj-")
        cls.built = copy_project(os.path.join(cls.base, "p"))
        r = lake_build(cls.built)
        assert os.path.exists(os.path.join(cls.built, ".lake", "build", "lib", "lean", "Lakeproj",
                                           "A.olean")), r.stdout + r.stderr

    @classmethod
    def tearDownClass(cls):
        """Remove the built copy."""
        shutil.rmtree(cls.base, ignore_errors=True)

    def setUp(self):
        """Create a per-test temporary directory and arm a TEST_TIMEOUT-second alarm."""
        self.apps = []
        self.tmp = tempfile.mkdtemp(prefix="ideil-proj-t-")
        signal.signal(signal.SIGALRM, _alarm)
        signal.alarm(TEST_TIMEOUT)

    def tearDown(self):
        """Disarm the alarm, dump and close each started app and remove the temporary directory."""
        signal.alarm(0)
        for a in self.apps:
            a.dump("%s-%s" % (self.ENGINE, self.id().split(".")[-1]))
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def app(self, path, cols=COLS):
        """Start the app on `path` with this class's engine and no debounce, at `cols` x ROWS cells,
        and wait for the title bar.
        """
        a = App(path, cols, ROWS, env={"IDEIL_ENGINE": self.ENGINE, "IDEIL_DEBOUNCE_MS": "0"})
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def idle(self, a, timeout=40):
        """Wait until the status bar shows this engine idle (`<engine> idle`), up to `timeout` seconds.
        """
        a.wait_until(lambda x: (self.ENGINE + " idle") in x.row(STATUS_ROW), "engine idle", timeout)

    def markers(self, a, n):
        """The diagnostic marker characters of the first `n` screen rows as one string."""
        return "".join(a.cell(i, MARK_COL).data for i in range(n))

    # -- tests ------------------------------------------------------------
    def test_imports_resolve_and_goals(self):
        """B.lean, which imports the package, opens without errors and the infoview shows the goal
        inside its `by` block.
        """
        t0 = time.time()
        a = self.app(os.path.join(self.built, "Lakeproj", "B.lean"))
        self.idle(a)
        log("%s: open B.lean to idle %.2f s" % (self.ENGINE, time.time() - t0))
        text = a.text()
        self.assertEqual(self.markers(a, 10).strip(), "", text)
        for bad in ("unknown", "Unknown", "not found", "error"):
            self.assertNotIn(bad, a.row(MSG_ROW))
        # goals inside the `by` block: line 8 is `  exact double_eq m`
        a.send_keys("<F9><Down>" * 1)
        a.send_keys("<Down>" * 6 + "<End>")
        a.wait_for(r"Ln 8, Col 20")
        # Home goes to the first non-blank column (was: column 0, then two Rights)
        a.send_keys("<Home>")
        a.wait_for(r"Ln 8, Col 3 ")
        t = a.wait_for(r"⊢ m \+ m = 2 \* m", timeout=20)
        self.assertIn("m : Nat", t)

    def test_build_streams_and_jumps(self):
        """F7 streams the build output into the panel, ends with the exit line and error text, and
        Ctrl-E jumps to the file's own error; Esc hides the panel.
        """
        t0 = time.time()
        a = self.app(os.path.join(self.built, "Lakeproj", "Bad.lean"))
        a.wait_until(lambda x: x.cell(5, MARK_COL).data == "E", "error marker on line 6", 40)
        log("%s: open Bad.lean to first diagnostic %.2f s" % (self.ENGINE, time.time() - t0))
        self.idle(a)
        a.send_keys("<F7>")
        # streamed: the panel header while running, then the exit line
        a.wait_for(r"Build: (running|exit)", timeout=10)
        t = a.wait_for(r"Build: exit 1 in \d+\.\d s, 1 error", timeout=60)
        self.assertRegex(t, r"error: Lakeproj/Bad\.lean:6:8: Unknown identifier")
        # The panel header names its tabs and the key (F8, Ctrl-E alias)
        self.assertIn("F8 next", t)
        a.send_keys("<C-Home>")
        a.wait_for(r"Ln 1, Col 1 ")
        a.send_keys("<C-e>")
        t = a.wait_for(r"Ln 6, Col 9 ")
        # F8 / Ctrl-E walk the file's own diagnostics by position (the same 6:8 error);
        # build errors in other files are reached through the Problems tab or F8 in a file
        # without diagnostics (test_build_error_in_other_file)
        self.assertRegex(a.row(MSG_ROW), r"error 1/1: ")
        # Esc hides the panel
        a.send_keys("<Esc>")
        a.wait_for_not(r"Build: exit")

    def test_build_error_in_other_file(self):
        """After a failed build, F8 in a file without errors opens the file with the error in a
        second tab at the error position.
        """
        a = self.app(os.path.join(self.built, "Lakeproj", "B.lean"))
        self.idle(a)
        a.send_keys("<F7>")
        a.wait_for(r"Build: exit 1 in", timeout=60)
        a.send_keys("<F8>")
        a.wait_for(r"build 1/1: Lakeproj/Bad\.lean:6:8")
        # The file is opened in a second tab at the error
        a.wait_until(lambda x: re.search(r"Bad\.lean  \[2/2\]  Ln 6, Col 9 ", x.row(STATUS_ROW)),
                     "Bad.lean opened at 6:9", 20)
        self.assertRegex(a.row(0), r"^ B\.lean  Bad\.lean ")

    def test_unbuilt_project(self):
        """In a never-built project the embedded engine asks for a build (F7), after which, as with
        the external engine, the import resolves and no error markers remain.
        """
        root = copy_project(os.path.join(self.tmp, "fresh"))
        a = self.app(os.path.join(root, "Lakeproj", "B.lean"))
        if self.ENGINE == "embedded":
            # embedded: Lake is asked with --no-build, so the user is told to build
            a.wait_for(r"run build \(F7\)", timeout=40)
            self.idle(a)
            a.send_keys("<F7>")
            a.wait_for(r"Build: exit 1 in", timeout=60)
        # after the build (embedded: auto restart) or the server's own setup-file
        # (external), the import resolves
        self.idle(a)
        a.wait_until(lambda x: self.markers(x, 10).strip() == "", "no error markers", 40)

    def test_kernel_check_in_project(self):
        """The second checker's check after opening still runs on a file that imports the package
        (not applicable with the external engine). The file holds an `example`, which the export
        leaves out: the acceptance is of the judged part, with the counts and no tick.
        """
        # The check after open works on a file that imports the package
        a = self.app(os.path.join(self.built, "Lakeproj", "B.lean"), cols=160)
        self.idle(a)
        want = ("check: partly judged: con-leche accepted 1, 1 not judged"
                if self.ENGINE == "embedded" else "check: n/a (external)")
        a.wait_until(lambda x: want in x.row(STATUS_ROW), want, 30)

    def test_foreign_toolchain_shown(self):
        """A project pinned to a toolchain that is not installed shows the tag in the status bar, a
        warning, and is routed to the external engine.
        """
        # a project pinned to another (not installed) toolchain: tag in the status bar,
        # a warning on the message line
        root = copy_project(os.path.join(self.tmp, "other"))
        with open(os.path.join(root, "lean-toolchain"), "w") as f:
            f.write("leanprover/lean4:v4.99.0\n")
        a = self.app(os.path.join(root, "Lakeproj", "A.lean"), cols=160)
        a.wait_for(r"project: .*v4\.99\.0", timeout=40)
        a.wait_until(lambda x: "[v4.99.0 not installed]" in x.row(STATUS_ROW), "toolchain tag", 40)
        # The embedded/supervised engines cannot import another toolchain's
        # oleans, so every engine choice routes this project to the external engine
        a.wait_until(lambda x: "external" in x.row(STATUS_ROW), "external engine", 40)

    def test_not_a_project(self):
        """F7 on a file outside any Lake project says it is not in a Lake project."""
        p = os.path.join(self.tmp, "solo.lean")
        with open(p, "w") as f:
            f.write("theorem t : 1 = 1 := rfl\n")
        a = self.app(p)
        self.idle(a)
        a.send_keys("<F7>")
        a.wait_for(r"not in a Lake project")


for _e in ENGINES:
    _cls = type("TestProject_" + _e, (_Project, unittest.TestCase), {"ENGINE": _e})
    globals()[_cls.__name__] = _cls
del _cls

if __name__ == "__main__":
    unittest.main()
